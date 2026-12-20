import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  t.view.physicalSize = Size(width, 960);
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
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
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
              target == m ? {'parent': 'music:root'} : {'section': 'Playlists'},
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
