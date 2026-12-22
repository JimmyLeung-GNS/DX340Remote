import 'dart:ui' show SemanticsAction;

import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/player_volume.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

final output = 'a' * 32;

Json player({
  int level = 30,
  String token = 'session-1',
  String? route,
  bool authorized = true,
  bool busy = false,
  bool playing = false,
}) {
  final data = snapshot(
    authorized: authorized,
    mutation: busy,
    caps: {'canAdjustVolume': true, 'canPlay': true, 'canPause': true},
  );
  data['state'].addAll({
    'outputRevision': route ?? output,
    'playing': playing,
    'playbackState': playing ? 3 : 2,
    'volume': <String, dynamic>{
      'minimum': 0,
      'maximum': 100,
      'current': level,
      'levelToken': token,
      'verified': false,
      'outputLabel': 'Wired headphones',
    },
  });
  return data;
}

Json command(int from, int target, {bool confirmed = false}) => {
  'type': 'ADJUST_VOLUME',
  'args': {
    'targetVolume': target,
    'expectedVolume': from,
    'levelToken': 'session-1',
    'outputRevision': output,
    if (confirmed) 'confirmIncrease': true,
  },
};

void main() {
  test(
    'only a current, valid, explicitly adjustable player can set a level',
    () async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)..accept(player());
      addTearDown(remote.dispose);
      expect(remote.canSetLevel, isTrue);
      for (final value in [-1, 30, 101, 36]) {
        expect(
          await remote.setVolumeLevel(value, gesture: remote.volumeGesture),
          isFalse,
        );
      }
      for (final sample in [
        player(level: 101),
        player(level: -1),
        player(token: ''),
        player(route: 'invalid'),
        player(authorized: false),
        player(busy: true),
      ]) {
        remote.accept(sample);
        expect(
          await remote.setVolumeLevel(29, gesture: remote.volumeGesture),
          isFalse,
        );
      }
      for (final edit in [
        {'minimum': -1},
        {'maximum': 30.5},
        {'current': '30'},
        {'verified': true},
        {'levelToken': null},
        {'maximum': 0},
        {'minimum': 31},
      ]) {
        final snap = player();
        snap['state']['volume'].addAll(edit);
        remote.accept(snap);
        expect(remote.deviceVolume, isNull);
        expect(
          await remote.setVolumeLevel(29, gesture: remote.volumeGesture),
          isFalse,
        );
      }
      expect(bridge.calls, isEmpty);
    },
  );

  test(
    'a wheel move, output change, background or reconnect retires the gesture',
    () async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)..accept(player());
      addTearDown(remote.dispose);
      for (final change in [
        () => remote.accept(player(level: 31)),
        () => remote.accept(player(token: 'new')),
        () => remote.accept(player(route: 'b' * 32)),
        () => remote.accept(player(authorized: false)),
        () {
          final changed = player();
          changed['state']['sourceEpoch'] = 'other-session';
          remote.accept(changed);
        },
        () {
          final changed = player();
          changed['state']['volume']['maximum'] = 80;
          remote.accept(changed);
        },
        () {
          remote.setForeground(false);
          remote.setForeground(true);
        },
        () {
          remote.restoreTab(3);
          remote.restoreTab(0);
        },
      ]) {
        final old = remote.volumeGesture;
        change();
        remote.accept(player());
        expect(await remote.setVolumeLevel(29, gesture: old), isFalse);
      }
      expect(bridge.calls, isEmpty);
    },
  );

  test(
    'stale dispatch is rejected even after a positive confirmation',
    () async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)..accept(player());
      addTearDown(remote.dispose);
      var changed = false;
      remote.addListener(() {
        if (!changed && remote.busy) {
          changed = true;
          remote.accept(player(level: 31));
        }
      });
      await remote.setVolumeLevel(
        50,
        gesture: remote.volumeGesture,
        confirmIncrease: true,
      );
      expect(bridge.calls, isEmpty);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    Future<(Remote, FakeBridge)> open(
      WidgetTester t, {
      int level = 30,
      Size size = const Size(393, 852),
      double scale = 1,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final bridge = FakeBridge();
      final remote = Remote(bridge);
      await t.pumpWidget(DX340App(remote: remote));
      await t.pumpAndSettle();
      bridge.calls.clear();
      remote.accept(player(level: level));
      await t.pumpAndSettle();
      if (find.byType(PlayerVolume).evaluate().isEmpty) {
        // At large text sizes, the list constructs this row only after scrolling.
        await t.scrollUntilVisible(
          find.byType(PlayerVolume),
          150,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 15,
        );
        await t.pumpAndSettle();
      }
      expect(find.byType(PlayerVolume), findsOneWidget);
      await t.ensureVisible(find.byType(Slider));
      await t.pumpAndSettle();
      expect(bridge.calls, isEmpty);
      return (remote, bridge);
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets(
      '$platform live scale, no setup, paused minus and plus return to baseline',
      (t) async {
        final (r, b) = await open(t);
        expect(find.text('Read only'), findsNothing);
        expect(find.text('Wired headphones'), findsOneWidget);
        expect(find.textContaining('Confirmed range'), findsNothing);
        final slider = t.widget<Slider>(find.byType(Slider));
        expect([slider.min, slider.value, slider.max], [0, 30, 100]);
        await t.tap(find.byTooltip('Volume down'));
        await t.pumpAndSettle();
        expect(b.calls.single.$2, command(30, 29));
        b.calls.clear();
        r.accept(player(level: 29));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Volume up'));
        await t.pumpAndSettle();
        expect(b.calls.single.$2, command(29, 30));
        b.calls.clear();
        r.accept(player(playing: true));
        await t.pumpAndSettle();
        expect(t.widget<Slider>(find.byType(Slider)).value, 30);
        expect(b.calls, isEmpty);
        await close(t);
      },
    );

    testWidgets('$platform an accessibility adjustment is one player step', (
      t,
    ) async {
      final (r, b) = await open(t);
      final slider = find.byType(Slider);
      for (final delta in [-1, 1]) {
        final node = t.getSemantics(slider);
        final action = delta < 0
            ? SemanticsAction.decrease
            : SemanticsAction.increase;
        expect(node.getSemanticsData().hasAction(action), isTrue);
        expect(node.value, '30 of 100');
        node.owner!.performAction(node.id, action);
        await t.pumpAndSettle();
        expect(b.calls.single.$2, command(30, 30 + delta));
        b.calls.clear();
        r.accept(player());
        await t.pumpAndSettle();
      }
      await close(t);
    });

    testWidgets(
      '$platform a busy player or an interrupted press cannot change volume',
      (t) async {
        final (r, b) = await open(t);
        final minus = find.byTooltip('Volume down');
        final press = await t.startGesture(t.getCenter(minus));
        r.accept(player(level: 29));
        r.accept(player());
        await press.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        r.accept(player(busy: true));
        await t.pump();
        expect(t.widget<Slider>(find.byType(Slider)).onChanged, isNull);
        await t.tap(minus);
        await t.pump();
        expect(b.calls, isEmpty);
        r.accept(player(playing: true));
        await t.pumpAndSettle();
        await t.tap(minus);
        await t.pumpAndSettle();
        expect(b.calls.single.$2, command(30, 29));
        await close(t);
      },
    );

    testWidgets(
      '$platform a drag only sends once on release, track taps and cancelled drags send nothing',
      (t) async {
        final (r, b) = await open(t, level: 50);
        final slider = find.byType(Slider);
        final center = t.getCenter(slider);
        await t.tapAt(center + const Offset(64, 0));
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        final cancelled = await t.startGesture(center);
        await cancelled.moveBy(const Offset(-32, 0));
        await cancelled.moveBy(const Offset(-16, 0));
        await t.pump();
        await cancelled.cancel();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        final drag = await t.startGesture(center);
        await drag.moveBy(const Offset(-34, 0));
        await drag.moveBy(const Offset(-16, 0));
        await t.pump();
        expect(b.calls, isEmpty);
        final target = t.widget<Slider>(slider).value.round();
        expect(target, lessThan(50));
        await drag.up();
        await t.pumpAndSettle();
        expect(b.calls.single.$2, command(50, target));
        b.calls.clear();
        r.accept(player(level: target));
        await t.pumpAndSettle();
        expect(t.widget<Slider>(slider).value, target);
        await close(t);
      },
    );

    testWidgets('$platform stale drag cannot send even on release', (t) async {
      final (r, b) = await open(t, level: 50);
      final drag = await t.startGesture(t.getCenter(find.byType(Slider)));
      await drag.moveBy(const Offset(-42, 0));
      await t.pump();
      r.accept(player(level: 47));
      await drag.up();
      await t.pumpAndSettle();
      expect(b.calls, isEmpty);
      expect(t.widget<Slider>(find.byType(Slider)).value, 47);
      await close(t);
    });

    for (final result in ['cancel', 'stale', 'accept']) {
      testWidgets(
        '$platform large increase requires current confirmation ($result)',
        (t) async {
          final (r, b) = await open(t, level: 50);
          final drag = await t.startGesture(t.getCenter(find.byType(Slider)));
          await drag.moveBy(const Offset(36, 0));
          await drag.moveBy(const Offset(18, 0));
          await t.pump();
          final target = t.widget<Slider>(find.byType(Slider)).value.round();
          expect(target, greaterThan(55));
          await drag.up();
          await t.pumpAndSettle();
          expect(b.calls, isEmpty);
          expect(find.text('Raise volume to $target?'), findsOneWidget);
          if (result == 'stale') {
            r.accept(player(level: 47));
            await t.pumpAndSettle();
          }
          await t.tap(
            find.text(result == 'cancel' ? 'Cancel' : 'Set to $target'),
          );
          await t.pumpAndSettle();
          if (result == 'accept') {
            expect(b.calls.single.$2, command(50, target, confirmed: true));
          } else {
            expect(b.calls, isEmpty);
          }
          await close(t);
        },
      );
    }

    for (final size in [
      const Size(320, 568),
      const Size(852, 393),
      const Size(393, 852),
    ]) {
      testWidgets('$platform $size scaled controls keep the hardware limits', (
        t,
      ) async {
        final (r, b) = await open(t, level: 0, size: size, scale: 2.2);
        final minus = find.byTooltip('Volume down'),
            plus = find.byTooltip('Volume up');
        expect(
          t
              .widget<IconButton>(
                find.ancestor(of: minus, matching: find.byType(IconButton)),
              )
              .onPressed,
          isNull,
        );
        expect(t.getSize(minus).width, greaterThanOrEqualTo(44));
        expect(t.getSize(plus).height, greaterThanOrEqualTo(44));
        r.accept(player(level: 100));
        await t.pumpAndSettle();
        expect(
          t
              .widget<IconButton>(
                find.ancestor(of: plus, matching: find.byType(IconButton)),
              )
              .onPressed,
          isNull,
        );
        expect(b.calls, isEmpty);
        expect(t.takeException(), isNull);
        await close(t);
      });
    }
  }
}
