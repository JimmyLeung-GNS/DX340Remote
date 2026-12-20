import 'package:dx340_phone/apple_library.dart' show AppleSections;
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show frame;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

Json _player(
  String selected, {
  bool pending = false,
  bool wake = true,
  bool music = true,
  bool approved = true,
  String player = 'a',
  bool sections = true,
}) {
  final d = page(source: selected, authorized: approved, pending: pending);
  d['connectionSetup'] = {'coverScope': player * 32};
  final sources = objects(d['sources']);
  sources.first['name'] = 'Mango Player';
  sources.last['name'] = 'Apple Music';
  sources.first['capabilities']['canBrowseMusicFolder'] = music;
  sources.last['capabilities'].addAll({
    'appleSections': sections,
    'canWakeForLibrary': wake,
  });
  d['sources'] = sources;
  d['state'].addAll({
    'title': 'Still paused',
    'playing': false,
    'playbackState': 2,
  });
  return d;
}

Future<(Remote, FakeBridge)> _setup(
  WidgetTester t,
  TargetPlatform platform,
  Json initial, {
  double scale = 1,
  double width = 400,
  double height = 960,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final b = FakeBridge();
  final r = Remote(b);
  await t.pumpWidget(DX340App(remote: r));
  await t.pumpAndSettle();
  r.accept(initial);
  await t.pumpAndSettle();
  b.calls.clear();
  return (r, b);
}

void main() {
  const a = Remote.appleMusic, m = Remote.mango;
  const longTitle =
      'Opening night live concert at the hall (Anniversary tour, second encore, full version)';
  const longAlbum =
      'All concerts recorded live, including the extended anniversary edition and every guest appearance';
  Json playerSong({bool long = true}) {
    final d = _player(a)..['status'] = 'Connected to player';
    d['state'].addAll({
      'title': long ? longTitle : 'New track',
      'artist': 'Artist',
      'album': long ? longAlbum : 'New album',
      'duration': 240000,
      'position': 7000,
      'volume': {'current': 34, 'verified': false},
      'lyricsKey': '1' * 64,
    });
    d['state']['capabilities'].addAll({
      'canPlay': true,
      'canSeek': true,
      'canPrevious': true,
      'canNext': true,
    });
    return d;
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform long titles keep Play and both library shortcuts in place',
      (t) async {
        final (r, b) = await _setup(
          t,
          platform,
          playerSong(),
          width: 411,
          height: 824,
        );
        final labels = ['Music folders', 'Playlists'];
        List<Rect> buttons() => [
          t.getRect(
            (platform == TargetPlatform.iOS
                    ? find.bySemanticsLabel('Play')
                    : find.text('Play'))
                .hitTestable(),
          ),
          for (final text in labels) t.getRect(find.text(text).hitTestable()),
        ];
        final initial = buttons();
        expect(
          initial.last.bottom,
          lessThan(t.getTopLeft(find.text('Library').last).dy - 20),
        );
        r.accept(playerSong(long: false));
        await t.pumpAndSettle();
        expect(buttons(), initial);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform full song details are local and retire with the current track',
      (t) async {
        final (r, b) = await _setup(
          t,
          platform,
          playerSong(),
          width: 390,
          height: 776,
        );
        await t.tap(find.text(longTitle));
        await t.pumpAndSettle();
        expect(find.text('Song details'), findsOneWidget);
        expect(find.text(longAlbum), findsNWidgets(2));
        expect(t.widget<Text>(find.text(longAlbum).last).maxLines, isNull);
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        expect(find.text('Song details'), findsNothing);
        await t.tap(find.text(longTitle));
        await t.pumpAndSettle();
        r.accept(playerSong(long: false));
        await t.pumpAndSettle();
        expect(find.text(longAlbum), findsNothing);
        expect(find.text('Song details'), findsNothing);
        expect(b.calls, isEmpty);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform Refresh stays in reach above long titles and requests only state',
      (t) async {
        final (_, b) = await _setup(
          t,
          platform,
          playerSong(),
          width: 340,
          height: 640,
        );
        final refresh = find.bySemanticsLabel('Refresh player').hitTestable();
        expect(t.getCenter(refresh).dy, lessThan(90));
        await t.tap(refresh);
        await t.pumpAndSettle();
        expect(b.calls.single.$2['type'], 'GET_STATE');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform enlarged type can read the full track without a dialog',
      (t) async {
        final (_, b) = await _setup(
          t,
          platform,
          playerSong(),
          scale: 2,
          width: 320,
          height: 700,
        );
        expect(t.widget<Text>(find.text(longTitle)).maxLines, isNull);
        expect(t.widget<Text>(find.text(longAlbum)).maxLines, isNull);
        expect(
          find.bySemanticsLabel('Refresh player').hitTestable(),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final event in ['suspend', 'disconnect', 'player', 'metadata']) {
      testWidgets(
        '$platform a song preview closes on $event but survives progress',
        (t) async {
          final (r, b) = await _setup(
            t,
            platform,
            playerSong(),
            scale: 1.2,
            width: 375,
            height: 674,
          );
          await t.tap(find.text(longTitle));
          await t.pumpAndSettle();
          r.accept(playerSong()..['state']['position'] = 12000);
          await t.pumpAndSettle();
          expect(find.text('Song details'), findsOneWidget);
          switch (event) {
            case 'suspend':
              r.setForeground(false);
            case 'disconnect':
              r.accept(_player(a, approved: false));
            case 'player':
              r.accept(
                playerSong()..['connectionSetup']['coverScope'] = 'b' * 32,
              );
            case 'metadata':
              r.accept(playerSong()..['state']['artist'] = 'New artist');
          }
          await t.pumpAndSettle();
          expect(find.text('Song details'), findsNothing);
          expect(t.takeException(), isNull);
          expect(b.calls, isEmpty);
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets(
      '$platform a held title cannot open details of its replacement',
      (t) async {
        final (r, b) = await _setup(t, platform, playerSong());
        final tap = await t.startGesture(t.getCenter(find.text(longTitle)));
        r.accept(playerSong(long: false));
        await tap.up();
        await t.pumpAndSettle();
        expect(find.text('Song details'), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform return to checked playlists is local until explicit refresh',
      (t) async {
        final input = _player(a)
          ..['status'] = 'Connected to player'
          ..['library'] = (frame(end: false)
            ..['scopeSource'] = a
            ..['scopeEpoch'] = 'live-$a');
        final (r, b) = await _setup(t, platform, input);
        final checked = r.listLocation;
        expect(checked, isNotNull);
        await t.tap(find.text('Playlists'));
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        expect(r.listLocation, same(checked));
        expect(r.automaticLibrary, isFalse);
        expect(find.text('Track 0'), findsOneWidget);
        await t.tap(
          find.descendant(
            of: find.byType(AppleSections),
            matching: find.text('Playlists'),
          ),
        );
        await t.pump();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'section': 'Playlists'});
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('$platform Music folder root after an expired assisted page', (
      t,
    ) async {
      final input = _player(m)
        ..['library'] = {
          'uiAssisted': true,
          'invalidated': true,
          'revision': 'obsolete',
          'requestedParent': 'mango-ui:expired',
          'scopeSource': m,
          'scopeEpoch': 'live-$m',
        };
      final (r, b) = await _setup(t, platform, input);
      expect(r.libraryInvalidated, isTrue);
      await t.tap(find.text('Music folders'));
      await t.pumpAndSettle();
      // Both native bridges reject every parent, even a symbolic root,
      // when the last assisted page expired. A root request sends no ID.
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2, isEmpty);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
    for (final current in [m, a]) {
      for (final target in [m, a]) {
        final name = target == m ? 'Music folders' : 'Playlists';
        testWidgets(
          '$platform from $current opens $name without reading the other app',
          (t) async {
            final (r, b) = await _setup(t, platform, _player(current));
            final button = find.text(name);
            expect(button, findsOneWidget);
            await t.tap(button);
            await t.pumpAndSettle();
            if (target != current) {
              expect(b.calls.single.$2, {
                'type': 'SELECT_SOURCE',
                'args': {'source': target},
              });
              r.accept(_player(target, pending: true));
              expect(b.calls, hasLength(1));
              r.accept(_player(target));
              r.accept(_player(target));
              await t.pumpAndSettle();
            }
            expect(b.calls.map((c) => c.$1), [
              if (current != target) 'send',
              'browse',
            ]);
            expect(
              b.calls.last.$2,
              target == m ? {} : {'section': 'Playlists'},
            );
            expect(t.takeException(), isNull);
            await t.pumpWidget(const SizedBox());
            debugDefaultTargetPlatformOverride = null;
          },
        );
      }
    }

    testWidgets('$platform does not wake Apple Music just by switching apps', (
      t,
    ) async {
      final (_, b) = await _setup(t, platform, _player(m));
      await t.tap(find.text('Apple Music').last);
      await t.pumpAndSettle();
      expect(b.calls.single.$2, {
        'type': 'SELECT_SOURCE',
        'args': {'source': a},
      });
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
    testWidgets(
      '$platform only offers verified destinations and supports large text',
      (t) async {
        final (r, b) = await _setup(
          t,
          platform,
          _player(a, wake: false),
          scale: 2,
          width: 300,
        );
        expect(find.text('Playlists'), findsNothing);
        final folders = find.text('Music folders');
        await t.scrollUntilVisible(
          folders,
          240,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(folders, findsOneWidget);
        r.accept(_player(a, music: false, sections: false));
        await t.pumpAndSettle();
        expect(folders, findsNothing);
        expect(find.text('Playlists'), findsNothing);
        expect(b.calls, isEmpty);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('$platform long labels stack above the lyrics action', (
      t,
    ) async {
      final input = _player(a);
      input['state']['lyricsKey'] = '1' * 64;
      input['state']['capabilities']['canSeek'] = true;
      final (_, b) = await _setup(t, platform, input, scale: 1.65, width: 324);
      final seek = t.getRect(find.text('Back 10 seconds'));
      final lyrics = t.getRect(find.text('Lyrics'));
      expect(lyrics.top, greaterThan(seek.bottom));
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
      '$platform a held Player shortcut cannot switch another device',
      (t) async {
        final (r, b) = await _setup(t, platform, _player(a));
        final finger = await t.startGesture(
          t.getCenter(find.text('Music folders')),
        );
        r.accept(_player(a, approved: false));
        r.accept(_player(a, player: 'b'));
        await finger.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        expect(find.text('Music app'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  for (final reason in [
    'another epoch',
    'another app',
    'missing scope',
    'not playlists',
    'different layout',
    'not continuous',
    'no rows',
    'expired',
    'partway',
    'unverified actions',
  ]) {
    test('Player reads Playlists afresh for $reason', () async {
      final p = frame()
        ..['scopeSource'] = a
        ..['scopeEpoch'] = 'live-$a';
      switch (reason) {
        case 'another epoch':
          p['scopeEpoch'] = 'old';
        case 'another app':
          p['scopeSource'] = m;
        case 'missing scope':
          p.remove('scopeSource');
        case 'not playlists':
          p['appleSection'] = 'Artists';
        case 'different layout':
          p['appleLayout'] = 'tracks';
        case 'not continuous':
          p['continuous'] = false;
        case 'no rows':
          p['items'] = [];
        case 'expired':
          p['invalidated'] = true;
        case 'partway':
          p['page'] = 1;
        case 'unverified actions':
          p['uiAssisted'] = false;
      }
      final b = FakeBridge();
      final r = Remote(b)..accept(_player(a)..['library'] = p);
      addTearDown(r.dispose);
      expect(r.openFromPlayer(a, r.playbackGesture), isTrue);
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2, {'section': 'Playlists'});
    });
  }
  for (final loss in [
    'Music grant',
    'Apple wake',
    'Apple sections',
    'link',
    'other player',
    'background',
    'leave',
    'timeout',
  ]) {
    testWidgets('Player shortcut drops a pending library switch after $loss', (
      t,
    ) async {
      final target = loss.startsWith('Apple') ? a : m;
      final source = target == a ? m : a;
      final (r, b) = await _setup(t, TargetPlatform.android, _player(source));
      await t.tap(find.text(target == a ? 'Playlists' : 'Music folders'));
      await t.pumpAndSettle();
      expect(b.calls.single.$2['type'], 'SELECT_SOURCE');
      switch (loss) {
        case 'link':
          r.accept(_player(source, approved: false));
        case 'other player':
          r.accept(_player(target, player: 'b'));
        case 'Music grant':
          r.accept(_player(target, music: false));
        case 'Apple wake':
          r.accept(_player(target, wake: false));
        case 'Apple sections':
          r.accept(_player(target, sections: false));
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'leave':
          await t.tap(find.text('Player').last);
        case 'timeout':
          await t.pump(const Duration(seconds: 10));
      }
      r.accept(_player(target));
      await t.pumpAndSettle();
      expect(b.calls, hasLength(1));
      expect(r.busy, isFalse);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
