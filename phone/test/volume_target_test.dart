import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

Json _player({
  int level = 33,
  String output = 'a',
  String profile = 'demo',
  bool verified = true,
}) {
  final data = snapshot(caps: {'canAdjustVolume': verified, 'canPlay': true});
  data['stateSampleId'] = 'initial';
  data['state'].addAll({
    'outputRevision': output * 32,
    'volume': <String, dynamic>{
      'current': level,
      'verified': verified,
      'verifiedMinimum': 31,
      'verifiedMaximum': 36,
      'profileId': profile,
    },
  });
  return data;
}

void main() {
  test('a new level during dispatch retires a verified volume press', () async {
    final b = FakeBridge();
    final r = Remote(b)..accept(_player());
    addTearDown(r.dispose);
    var changed = false;
    r.addListener(() {
      if (!changed && r.busy) {
        changed = true;
        r.accept(_player(level: 34));
      }
    });
    await r.adjustVolume(-1, gesture: r.volumeGesture);
    expect(b.calls, isEmpty);
    expect(r.busy, isFalse);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> setup(WidgetTester t, Json d) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(420, 940);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(d);
      await t.pumpAndSettle();
      b.calls.clear();
      return (r, b);
    }

    for (final change in [
      'route',
      'profile',
      'level',
      'returned',
      'reverified',
      'Home',
      'same',
    ]) {
      for (final draw in [true, false]) {
        testWidgets('$platform held volume, $change redraw=$draw', (t) async {
          final (r, b) = await setup(t, _player());
          final button = find.text('Volume down');
          final press = await t.startGesture(t.getCenter(button));
          switch (change) {
            case 'route':
              r.accept(_player(output: 'b'));
            case 'profile':
              r.accept(_player(profile: 'another'));
            case 'level':
              r.accept(_player(level: 34));
            case 'returned':
              r.accept(_player(level: 34));
              r.accept(_player());
            case 'reverified':
              r.accept(_player(verified: false));
              r.accept(_player());
            case 'Home':
              r.setForeground(false);
              r.setForeground(true);
            case 'same':
              r.accept(_player());
          }
          if (draw) await t.pump();
          await press.up();
          await t.pumpAndSettle();
          expect(b.calls, hasLength(change == 'same' ? 1 : 0));
          b.calls.clear();
          if (change == 'Home' || change == 'same') {
            await t.tap(button);
            await t.pumpAndSettle();
            expect(b.calls, isEmpty);
            r.accept(_player()..['stateSampleId'] = 'refreshed');
            await t.pumpAndSettle();
          }
          await t.tap(button);
          await t.pumpAndSettle();
          expect(b.calls.single.$2, {
            'type': 'ADJUST_VOLUME',
            'args': {
              'delta': -1,
              'expectedVolume': change == 'level' ? 34 : 33,
              'profileId': change == 'profile' ? 'another' : 'demo',
            },
          });
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }

    testWidgets(
      '$platform Setup explains local volume without sending commands',
      (t) async {
        final (r, b) = await setup(t, _player(verified: false));
        await t.tap(find.text('Setup').last);
        await t.pumpAndSettle();
        final guide = find.text('Set up phone volume');
        await t.ensureVisible(guide);
        await t.pumpAndSettle();
        await t.tap(guide);
        await t.pumpAndSettle();
        expect(find.textContaining('Companion → Phone volume'), findsOneWidget);
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        r.accept(_player(verified: true));
        await t.pumpAndSettle();
        expect(guide, findsNothing);
        expect(b.calls.where((call) => call.$1 == 'send'), isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform keeps a long read-only level visible at large text',
      (t) async {
        t.platformDispatcher.textScaleFactorTestValue = 3.2;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final (_, b) = await setup(t, _player(level: 65535, verified: false));
        t.view.physicalSize = const Size(320, 568);
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text('65535'),
          145,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.text('65535').hitTestable(), findsOneWidget);
        expect(find.text('Read only'), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final scale in [1.0, 2.2]) {
      testWidgets(
        '$platform $scale read-only help stays on the phone and updates the level',
        (t) async {
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          final (r, b) = await setup(t, _player(verified: false));
          expect(find.text('Read only'), findsOneWidget);
          expect(find.text('Volume up'), findsNothing);
          expect(find.text('33'), findsOneWidget);
          final button = find.bySemanticsLabel('About read-only volume');
          await t.ensureVisible(find.text('Read only'));
          await t.pumpAndSettle();
          final y = t.getCenter(find.byIcon(Icons.play_arrow)).dy;
          await t.tap(button);
          await t.pumpAndSettle();
          expect(
            find.textContaining('Playback works without volume setup.'),
            findsOneWidget,
          );
          r.accept(_player(level: 50, output: 'b', verified: false));
          await t.pumpAndSettle();
          await t.ensureVisible(find.text('Done'));
          await t.pumpAndSettle();
          await t.tap(find.text('Done'));
          await t.pumpAndSettle();
          expect(find.text('50'), findsOneWidget);
          expect(find.text('33'), findsNothing);
          expect(t.getCenter(find.byIcon(Icons.play_arrow)).dy, y);
          expect(b.calls, isEmpty);
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }
}
