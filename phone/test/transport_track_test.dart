import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'library_stability_test.dart' show librarySnapshot;
import 'remote_test.dart' show FakeBridge;

Json _track({
  String title = 'Overture',
  String album = 'Live',
  String artist = 'Duo',
  String epoch = 'one',
  bool playing = false,
  bool restart = false,
  int position = 30000,
}) {
  final d = librarySnapshot();
  d['state'].addAll({
    'title': title,
    'artist': artist,
    'album': album,
    'playing': playing,
    'playbackState': playing ? 3 : (restart ? 1 : 2),
    'sourceEpoch': epoch,
    'duration': 200000,
    'position': position,
    'outputRevision': 'a' * 32,
  });
  d['state']['capabilities'].addAll({
    'canPause': true,
    'canNext': true,
    'canPrevious': true,
    'canSeek': true,
    'restartCurrent': restart,
  });
  d['stateSampleId'] = 'sample-$position-$album';
  d['stateAgeMs'] = 0;
  return d;
}

void main() {
  for (final type in ['NEXT', 'PREVIOUS', 'SET_PLAYING', 'SEEK']) {
    test('$type rechecks the displayed track during dispatch', () async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)..accept(_track());
      addTearDown(remote.dispose);
      var changed = false;
      remote.addListener(() {
        if (!changed && remote.busy) {
          changed = true;
          remote.accept(_track(artist: 'Guest'));
        }
      });
      expect(await remote.command(type), isFalse);
      expect(bridge.calls, isEmpty);
      expect(remote.busy, isFalse);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> showPlayer(WidgetTester t, Json d) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(420, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final bridge = FakeBridge();
      final r = Remote(bridge);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(d);
      await t.pumpAndSettle();
      bridge.calls.clear();
      return (r, bridge);
    }

    for (final op in [
      'Play',
      'Pause',
      'Next',
      'Previous',
      'Seek',
      'Mini Play',
      'Mini Pause',
    ]) {
      for (final draw in [true, false]) {
        testWidgets('$platform held $op must not switch albums, redraw=$draw', (
          t,
        ) async {
          final pause = op.endsWith('Pause');
          final (r, b) = await showPlayer(t, _track(playing: pause));
          if (op.startsWith('Mini')) {
            await t.tap(find.text('Library').last);
            await t.pumpAndSettle();
          }
          final control = op == 'Seek'
              ? find.text('Back 10 seconds').last
              : find.byIcon(switch (op) {
                  'Next' => Icons.skip_next,
                  'Previous' => Icons.skip_previous,
                  'Pause' || 'Mini Pause' => Icons.pause,
                  _ => Icons.play_arrow,
                }).last;
          b.calls.clear();
          final finger = await t.startGesture(t.getCenter(control));
          r.accept(_track(album: 'Studio', playing: pause));
          if (draw) await t.pump();
          await finger.up();
          await t.pumpAndSettle();
          expect(b.calls.where((x) => x.$1 == 'send'), isEmpty);
          await t.tap(control);
          await t.pumpAndSettle();
          expect(b.calls.where((x) => x.$1 == 'send'), hasLength(1));
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }

    for (final change in [
      'title',
      'artist',
      'restart',
      'other then back',
      'Home',
      'session',
      'playing',
      'position',
    ]) {
      testWidgets('$platform release Play just before rendering $change', (
        t,
      ) async {
        final (r, b) = await showPlayer(t, _track());
        final play = find.byIcon(Icons.play_arrow).last;
        final finger = await t.startGesture(t.getCenter(play));
        switch (change) {
          case 'title':
            r.accept(_track(title: 'Encore'));
          case 'artist':
            r.accept(_track(artist: 'Guest'));
          case 'restart':
            r.accept(_track(restart: true));
          case 'other then back':
            r.accept(_track(album: 'Another'));
            r.accept(_track());
          case 'Home':
            r.setForeground(false);
            r.setForeground(true);
          case 'session':
            r.accept(_track(epoch: 'two'));
          case 'playing':
            r.accept(_track(playing: true));
          case 'position':
            r.accept(_track(position: 35000));
        }
        await finger.up();
        await t.pumpAndSettle();
        expect(
          b.calls.where((x) => x.$1 == 'send'),
          hasLength(change == 'position' ? 1 : 0),
        );
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets(
      '$platform a fresh track does not move a separate library choice',
      (t) async {
        final (r, b) = await showPlayer(t, _track());
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final row = find.text('Song 1').last;
        final before = t.getCenter(row);
        final finger = await t.startGesture(before);
        r.accept(_track(title: 'Encore'));
        await t.pump();
        expect(t.getCenter(row), before);
        await finger.up();
        await t.pumpAndSettle();
        expect(
          b.calls.where((x) => x.$1 == 'send').single.$2['type'],
          'PLAY_ITEM',
        );
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
