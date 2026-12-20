import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

Json paused({
  bool previous = true,
  bool next = true,
  String revision = 'a',
  bool playing = false,
  bool legacy = false,
  String source = Remote.mango,
}) {
  final d = snapshot(source: source);
  d['state'].addAll({
    'title': 'Calling',
    'playing': playing,
    'playbackState': playing ? 3 : 2,
    'position': 11532,
    'duration': 323000,
    'outputRevision': 'b' * 32,
    if (!legacy)
      'mangoAdjacent': {
        'previous': previous,
        'next': next,
        'revision': revision * 32,
      },
  });
  d['state']['capabilities'].addAll({
    'canPlayNativeItem': true,
    'canPause': true,
    'canNext': true,
    'canPrevious': true,
  });
  return d;
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> show(
      WidgetTester t,
      Json d, {
      double width = 390,
      double scale = 1,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = Size(width, 1060);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final bridge = FakeBridge();
      final r = Remote(bridge);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(d);
      await t.pumpAndSettle();
      bridge.calls.clear();
      return (r, bridge);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    }

    for (final forward in [true, false]) {
      final icon = forward ? Icons.skip_next : Icons.skip_previous;
      final direction = forward ? 'next' : 'previous';
      final other = forward ? Icons.skip_previous : Icons.skip_next;
      testWidgets('$platform paused Mango explicitly plays $direction', (
        t,
      ) async {
        final (r, b) = await show(t, paused(previous: !forward, next: forward));
        expect(find.text('Play $direction'), findsOneWidget);
        expect(find.bySemanticsLabel('Play $direction song'), findsOneWidget);
        await t.tap(find.byIcon(other));
        expect(b.calls, isEmpty);
        await t.tap(find.byIcon(icon));
        await t.pumpAndSettle();
        expect(b.calls.single.$1, 'send');
        expect(b.calls.single.$2, {
          'type': 'PLAY_ADJACENT',
          'args': {
            'direction': direction,
            'revision': 'a' * 32,
            'outputRevision': 'b' * 32,
          },
        });
        b.calls.clear();
        r.accept(paused(playing: true, legacy: true));
        await t.pumpAndSettle();
        await t.tap(find.byIcon(icon));
        expect(b.calls.single.$2, {
          'type': forward ? 'NEXT' : 'PREVIOUS',
          'args': {'outputRevision': 'b' * 32},
        });
        await done(t);
      });

      for (final redraw in [false, true]) {
        testWidgets(
          '$platform retires held $direction on queue change, redraw=$redraw',
          (t) async {
            final (r, b) = await show(t, paused());
            final finger = await t.startGesture(t.getCenter(find.byIcon(icon)));
            r.accept(paused(revision: 'c'));
            r.accept(paused());
            if (redraw) await t.pump();
            await finger.up();
            await t.pumpAndSettle();
            expect(b.calls, isEmpty);
            await done(t);
          },
        );
      }
    }

    for (final state in [0, 1, 6]) {
      testWidgets(
        '$platform distinct adjacent choices after a route stop, state $state',
        (t) async {
          final d = paused();
          d['state']['playbackState'] = state;
          d['state']['capabilities']['restartCurrent'] = true;
          final (_, b) = await show(t, d);
          await t.tap(find.byIcon(Icons.skip_next));
          expect(b.calls.single.$2['type'], 'PLAY_ADJACENT');
          expect(b.calls.single.$2['args']['direction'], 'next');
          b.calls.clear();
          await t.tap(find.byIcon(Icons.play_arrow));
          expect(b.calls.single.$2, {
            'type': 'SET_PLAYING',
            'args': {'playing': true, 'outputRevision': 'b' * 32},
          });
          await done(t);
        },
      );
    }

    if (platform == TargetPlatform.android) {
      for (final width in [320.0, 411.0]) {
        testWidgets('Restart stays on one line after route loss at $width', (
          t,
        ) async {
          final d = paused();
          d['state']['playbackState'] = 1;
          d['state']['capabilities']['restartCurrent'] = true;
          await show(t, d, width: width);
          final restart = find.text('Restart');
          expect(restart, findsOneWidget);
          expect(t.getSize(restart).height, lessThan(30));
          await done(t);
        });
      }
    }

    testWidgets(
      '$platform missing, malformed or unavailable choices never dispatch a raw skip',
      (t) async {
        final (r, b) = await show(t, paused());
        for (final bad in [
          <String, dynamic>{'mangoAdjacent': {}},
          {'mangoAdjacent': null},
          {'mangoAdjacent': 1},
          {
            'mangoAdjacent': {
              'revision': 'a' * 32,
              'next': 'true',
              'previous': false,
            },
          },
          {'outputRevision': null},
          {'playbackState': 6},
          {'playing': true},
          {
            'capabilities': {'canNext': true, 'canPrevious': true},
          },
        ]) {
          final d = paused();
          d['state'] = <String, dynamic>{...d['state'], ...bad};
          r.accept(d);
          await t.pumpAndSettle();
          await t.tap(find.byIcon(Icons.skip_next));
          await t.tap(find.byIcon(Icons.skip_previous));
          expect(b.calls, isEmpty, reason: bad.toString());
        }
        await done(t);
      },
    );

    testWidgets(
      '$platform keeps skip behavior for Apple Music and older Companions',
      (t) async {
        final (r, b) = await show(t, paused(legacy: true));
        for (final d in [
          paused(legacy: true),
          paused(source: Remote.appleMusic, legacy: true),
        ]) {
          r.accept(d);
          await t.pumpAndSettle();
          b.calls.clear();
          await t.tap(find.byIcon(Icons.skip_next));
          expect(b.calls.single.$2['type'], 'NEXT');
        }
        await done(t);
      },
    );

    for (final size in [
      (320.0, 1.0),
      (390.0, 1.3),
      (320.0, 2.0),
      (430.0, 2.4),
    ]) {
      testWidgets('$platform adjacent targets fit ${size.$1} at ${size.$2}x', (
        t,
      ) async {
        final (r, b) = await show(t, paused(), width: size.$1, scale: size.$2);
        await t.ensureVisible(find.byIcon(Icons.skip_next));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.bySemanticsLabel('Play next song'), findsOneWidget);
        expect(find.bySemanticsLabel('Play previous song'), findsOneWidget);
        expect(find.text('Play').evaluate().length, lessThanOrEqualTo(1));
        final nextX = t.getCenter(find.byIcon(Icons.skip_next)).dx;
        await t.tap(find.byIcon(Icons.skip_next));
        expect(b.calls.single.$2['type'], 'PLAY_ADJACENT');
        r.accept(paused(playing: true, legacy: true));
        await t.pumpAndSettle();
        expect(t.getCenter(find.byIcon(Icons.skip_next)).dx, nextX);
        expect(t.takeException(), isNull);
        await done(t);
      });
    }
  }
}
