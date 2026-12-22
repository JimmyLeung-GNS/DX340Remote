import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

const m = Remote.mango, a = Remote.appleMusic;
Json player(
  String selected,
  Set<String> installed, {
  bool categories = true,
  bool compactList = false,
}) {
  final data = page(source: selected);
  data['connectionSetup'] = {'coverScope': 'a' * 32};
  final list = objects(data['sources']);
  for (final app in list) {
    final id = app['id'];
    app['name'] = id == a ? 'Apple Music' : 'Mango Player';
    app['installed'] = installed.contains(id);
    app['availability'] = installed.contains(id) ? 'available' : 'disabled';
    if (!installed.contains(id)) {
      app['capabilities'] = {
        'canBrowse': false,
        'canPlay': false,
        'reason': 'App disabled',
      };
    } else if (id == a) {
      app['capabilities']['appleSections'] = true;
    } else {
      app['capabilities']['canBrowseMangoCategories'] = categories;
    }
  }
  data['sources'] = compactList
      ? list.where((s) => s['installed'] == true).toList()
      : list;
  data['state']['capabilities'] = list.singleWhere(
    (s) => s['id'] == selected,
  )['capabilities'];
  return data;
}

void main() {
  test(
    'reject an empty or unknown switch even with both players available',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(player(m, {m, a}));
      await r.command('SELECT_SOURCE', {'playing': false});
      await r.command('SELECT_SOURCE', {'source': 'other'});
      expect(b.calls, isEmpty);
      r.dispose();
    },
  );

  for (final single in [a, m]) {
    for (final compact in [true, false]) {
      test(
        'only $single with compact list $compact uses the real root once',
        () async {
          final b = FakeBridge();
          final r = Remote(b)
            ..accept(player(single, {single}, compactList: compact))
            ..restoreTab(1);
          expect(r.hasLibraryChoices, isTrue);
          await r.openLibrary(single == m ? a : m);
          expect(b.calls, isEmpty);
          await r.openLibrary(single);
          expect(b.calls.single.$1, 'browse');
          expect(
            b.calls.single.$2,
            single == m ? {} : {'section': 'Playlists'},
          );
          r.dispose();
        },
      );
    }
  }
  test(
    'disabled other app cannot finish a pending switch after returning',
    () async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(player(m, {a, m}))
        ..restoreTab(1);
      await r.openLibrary(a);
      expect(b.calls.single.$2['type'], 'SELECT_SOURCE');
      r.accept(player(m, {m}));
      expect(r.busy, isFalse);
      r.accept(player(a, {a, m}));
      expect(b.calls, hasLength(1));
      r.dispose();
    },
  );
  test(
    'the only remaining app is a deliberate switch, never a replay',
    () async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(player(m, {a}))
        ..restoreTab(1);
      expect(b.calls, isEmpty);
      await r.openLibrary(a);
      expect(b.calls.single.$2['type'], 'SELECT_SOURCE');
      r.accept(player(a, {a}));
      expect(b.calls.last.$2, {'section': 'Playlists'});
      r.dispose();
    },
  );
  test(
    'a disabled selected app takes precedence over stale playback and library hints',
    () async {
      final data = player(m, {});
      data['state']['capabilities'] = {
        'canPlay': true,
        'canBrowse': true,
        'canBrowseMusicFolder': true,
        'browseMode': 'direct',
      };
      final b = FakeBridge();
      final r = Remote(b)..accept(data);
      expect(r.can('canPlay'), isFalse);
      await r.enterTab(1);
      await r.command('SELECT_SOURCE', {'source': a});
      await r.command('SET_PLAYING', {'playing': true});
      expect(b.calls, isEmpty);
      await r.command('GET_STATE');
      expect(b.calls.single.$2['type'], 'GET_STATE');
      r.dispose();
    },
  );
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform a connected player never presents a missing app as playing',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final b = FakeBridge();
        final remote = Remote(b);
        await t.pumpWidget(DX340App(remote: remote));
        await t.pumpAndSettle();
        b.calls.clear();
        for (final installed in [
          <String>{},
          {a},
        ]) {
          final data = player(m, installed)
            ..['status'] = 'Player state refreshed.';
          data['state'].addAll({
            'title': 'Old Mango song',
            'playing': true,
            'playbackState': 3,
            'accessError': 'NOTIFICATION_ACCESS_REQUIRED',
            'volume': {'current': 5},
          });
          remote.accept(data);
          await t.pumpAndSettle();
          expect(find.text('Player connected'), findsOneWidget);
          expect(find.textContaining('Mango Player ·'), findsNothing);
          expect(find.text('Old Mango song'), findsNothing);
          expect(find.byTooltip('About read-only volume'), findsNothing);
          expect(find.textContaining('Notification access'), findsNothing);
          expect(
            find.text(
              installed.isEmpty
                  ? 'No supported music app is enabled.'
                  : 'Choose a music app below to start controlling it.',
            ),
            findsOneWidget,
          );
          expect(b.calls, isEmpty);
        }
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  test(
    'removal and reinstallation retire a held shortcut even on the same app',
    () {
      final b = FakeBridge();
      final r = Remote(b)..accept(player(m, {m}));
      final gesture = r.playbackGesture;
      final track = r.transportGesture;
      r.accept(player(m, {}));
      r.accept(player(m, {m}));
      expect(r.openFromPlayer(m, gesture), isFalse);
      expect(r.currentTransport(track), isFalse);
      expect(b.calls, isEmpty);
      r.dispose();
    },
  );
  test('native categories require the connected Mango browser', () async {
    final b = FakeBridge();
    final r = Remote(b)
      ..accept(player(m, {m, a}, categories: false))
      ..restoreTab(1);
    await r.mangoCategories();
    expect(b.calls, isEmpty);
    r.accept(player(m, {m}, categories: true));
    await r.mangoCategories();
    expect(b.calls.single.$2, {'parent': 'mango-native:root'});
    r.dispose();
  });
  test(
    'duplicate and incomplete source records do not enable a shortcut or switch',
    () async {
      for (final problem in ['duplicate', 'unknown', 'conflict']) {
        final b = FakeBridge();
        final data = player(m, {m, a});
        final list = objects(data['sources']);
        switch (problem) {
          case 'duplicate':
            list.add(list.last);
          case 'unknown':
            list.last.remove('installed');
          case 'conflict':
            list.last['availability'] = 'disabled';
        }
        data['sources'] = list;
        final r = Remote(b)
          ..accept(data)
          ..restoreTab(1);
        expect(r.offersShortcut(a), isFalse);
        await r.openLibrary(a);
        expect(b.calls, isEmpty);
        r.dispose();
      }
    },
  );
  for (final os in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final single in [m, a, 'none']) {
      for (final large in [false, true]) {
        testWidgets(
          '$os $single app large text $large shows only usable actions',
          (t) async {
            debugDefaultTargetPlatformOverride = os;
            addTearDown(() => debugDefaultTargetPlatformOverride = null);
            t.view.physicalSize = Size(large ? 320 : 390, large ? 670 : 920);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            t.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
            addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
            final b = FakeBridge();
            final r = Remote(b);
            await t.pumpWidget(DX340App(remote: r));
            await t.pumpAndSettle();
            r.accept(
              player(single == a ? a : m, single == 'none' ? {} : {single}),
            );
            await t.pumpAndSettle();
            b.calls.clear();
            expect(find.textContaining(' · unavailable'), findsNothing);
            if (single == 'none') {
              await t.scrollUntilVisible(
                find.text('No supported music app is enabled.'),
                220,
                scrollable: find
                    .descendant(
                      of: find.byType(ListView),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              );
              expect(
                find.text('No supported music app is enabled.'),
                findsOneWidget,
              );
            }
            await t.tap(find.text('Library').last);
            await t.pumpAndSettle();
            expect(
              find.bySemanticsLabel('Apple Music'),
              single == a ? findsOneWidget : findsNothing,
            );
            expect(
              find.bySemanticsLabel('Music'),
              single == m ? findsOneWidget : findsNothing,
            );
            expect(find.text('Browse source library'), findsNothing);
            if (single == m) {
              final categories = find.bySemanticsLabel('Mango categories');
              expect(categories, findsOneWidget);
              b.calls.clear();
              await t.tap(categories);
              await t.pumpAndSettle();
              expect(b.calls.single.$2, {'parent': 'mango-native:root'});
            } else if (single == a) {
              expect(b.calls.single.$2, {'section': 'Playlists'});
            } else {
              expect(b.calls, isEmpty);
            }
            expect(t.takeException(), isNull);
            await t.pumpWidget(const SizedBox());
            debugDefaultTargetPlatformOverride = null;
          },
        );
      }
    }
  }
}
