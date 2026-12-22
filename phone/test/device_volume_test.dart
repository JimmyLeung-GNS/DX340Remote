import 'dart:ui' show SemanticsAction;

import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/player_volume.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

final output = 'a' * 32;
int _sample = 0;

class RefusedVolume extends FakeBridge {
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    await super.call(method, args);
    if (args['type'] == 'ADJUST_VOLUME') {
      throw PlatformException(code: 'VOLUME_UNAVAILABLE');
    }
  }
}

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
  data['stateSampleId'] = 'sample-${++_sample}';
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
    'a refused volume method checks the player once without replay',
    () async {
      final bridge = RefusedVolume();
      final r = Remote(bridge)
        ..accept(player()..['stateSampleId'] = 'original');
      addTearDown(r.dispose);
      expect(await r.setVolumeLevel(28, gesture: r.volumeGesture), isFalse);
      expect(bridge.calls.map((c) => c.$2['type']), [
        'ADJUST_VOLUME',
        'GET_STATE',
      ]);
      r.accept(player()..['stateSampleId'] = 'original');
      expect(r.canSetLevel, isFalse);
      expect(r.canRefreshVolume, isTrue);
      r.accept(player());
      expect(r.canSetLevel, isTrue);
      expect(r.canRefreshVolume, isFalse);
      expect(bridge.calls, hasLength(2));
    },
  );

  test(
    'an interrupted bridge cannot restore the last volume from cache',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge);
      addTearDown(r.dispose);
      final cached = player();
      r.accept(cached);
      final original = r.volumeGesture;
      r.accept('{invalid');
      expect(r.authorized, isFalse);
      expect(r.canRefreshVolume, isFalse);
      r.accept(cached);
      expect(r.canSetLevel, isFalse);
      expect(r.canRefreshVolume, isTrue);
      expect(await r.setVolumeLevel(29, gesture: r.volumeGesture), isFalse);
      await r.refreshVolume();
      expect(bridge.calls.single.$2['type'], 'GET_STATE');
      r.accept(player(level: 25));
      expect(r.canSetLevel, isTrue);
      expect(await r.setVolumeLevel(29, gesture: original), isFalse);
      expect(bridge.calls, hasLength(1));
    },
  );

  test(
    'a missing sample or lost grant cannot rearm the cached level',
    () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      for (final lost in [
        player(authorized: false),
        player()..remove('stateSampleId'),
        player()..['stateSampleId'] = '  ',
      ]) {
        final before = player();
        r.accept(before);
        expect(r.canSetLevel, isTrue);
        r.accept(lost);
        expect(r.canSetLevel, isFalse);
        r.accept(before);
        expect(r.canSetLevel, isFalse);
        expect(r.canRefreshVolume, isTrue);
        r.accept(player());
        expect(r.canSetLevel, isTrue);
      }
    },
  );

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

    testWidgets('$platform returning waits for a new player sample', (t) async {
      final (r, b) = await open(t);
      r.accept(player()..['stateSampleId'] = 'old');
      r.setForeground(false);
      r.accept(player()..['stateSampleId'] = 'while-asleep');
      r.setForeground(true);
      // A cover or library callback can repeat the last background reading.
      r.accept(player()..['stateSampleId'] = 'while-asleep');
      await t.pumpAndSettle();
      expect(r.canSetLevel, isFalse);
      expect(t.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await t.tap(find.byTooltip('Volume up'));
      expect(b.calls, isEmpty);
      r.accept(player(level: 27)..['stateSampleId'] = 'fresh');
      await t.pumpAndSettle();
      expect(t.widget<Slider>(find.byType(Slider)).value, 27);
      await t.tap(find.byTooltip('Volume up'));
      expect(b.calls.single.$2, command(27, 28));
      await close(t);
    });

    testWidgets('$platform a transport receipt cannot confirm the level', (
      t,
    ) async {
      final (r, b) = await open(t);
      r.accept(player()..['stateSampleId'] = 'first');
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Volume down'));
      await t.pumpAndSettle();
      // Method-channel success may arrive before the first pending event.
      await t.tap(find.byTooltip('Volume down'));
      await t.pump();
      expect(b.calls, hasLength(1));
      r.accept(player(busy: true)..['stateSampleId'] = 'first');
      r.accept(player()..['stateSampleId'] = 'first');
      await t.pumpAndSettle();
      expect(r.canSetLevel, isFalse);
      r.accept(player(level: 29)..['stateSampleId'] = 'second');
      await t.pumpAndSettle();
      expect(r.canSetLevel, isTrue);
      expect(b.calls.single.$2, command(30, 29));
      await close(t);
    });

    testWidgets(
      '$platform missing native events leave a read-only recovery after the deadline',
      (t) async {
        final (r, b) = await open(t);
        await t.tap(find.byTooltip('Volume down'));
        await t.pumpAndSettle();
        expect(find.text('Checking volume…'), findsOneWidget);
        expect(r.canRefreshVolume, isFalse);
        await t.pump(const Duration(seconds: 13));
        await t.pumpAndSettle();
        expect(r.canSetLevel, isFalse);
        expect(find.text('Last volume'), findsOneWidget);
        expect(b.calls.single.$2, command(30, 29));
        await r.refreshVolume();
        expect(b.calls.map((c) => c.$2['type']), [
          'ADJUST_VOLUME',
          'GET_STATE',
        ]);
        expect(r.canSetLevel, isFalse);
        r.accept(player(level: 29));
        await t.pumpAndSettle();
        expect(r.canSetLevel, isTrue);
        await close(t);
      },
    );

    testWidgets(
      '$platform interrupted volume offers a read only after the timeout',
      (t) async {
        final (r, b) = await open(t);
        await t.tap(find.byTooltip('Volume down'));
        final pending = player()
          ..['volumeReadPending'] = true
          ..['stateReadPending'] = true;
        r.accept(pending);
        await t.pumpAndSettle();
        expect(find.byTooltip('Refresh volume'), findsNothing);
        expect(r.canSetLevel, isFalse);
        expect(find.text('Checking volume…'), findsOneWidget);
        r.accept({...pending, 'stateReadPending': false});
        await t.pumpAndSettle();
        expect(find.text('Last volume'), findsOneWidget);
        await t.ensureVisible(find.byTooltip('Refresh volume'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Refresh volume'));
        await t.pumpAndSettle();
        expect(r.canSetLevel, isFalse);
        expect(b.calls.map((c) => c.$2['type']), [
          'ADJUST_VOLUME',
          'GET_STATE',
        ]);
        r.accept(player(level: 29));
        await t.pumpAndSettle();
        expect(find.byTooltip('Refresh volume'), findsNothing);
        expect(r.canSetLevel, isTrue);
        expect(t.widget<Slider>(find.byType(Slider)).value, 29);
        await close(t);
      },
    );

    testWidgets(
      '$platform a cached return can refresh without a volume write',
      (t) async {
        final (r, b) = await open(t);
        final reading = player();
        r.accept(reading);
        r.setForeground(false);
        r.setForeground(true);
        r.accept({...reading, 'stateReadPending': true});
        await t.pumpAndSettle();
        expect(find.byTooltip('Refresh volume'), findsNothing);
        r.accept(reading);
        await t.pumpAndSettle();
        expect(find.text('Last volume'), findsOneWidget);
        await t.ensureVisible(find.byTooltip('Refresh volume'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Refresh volume'));
        await t.pumpAndSettle();
        expect(b.calls.single.$2['type'], 'GET_STATE');
        expect(r.canSetLevel, isFalse);
        r.accept(player(level: 28));
        await t.pumpAndSettle();
        expect(find.byTooltip('Refresh volume'), findsNothing);
        expect(r.canSetLevel, isTrue);
        await close(t);
      },
    );

    testWidgets('$platform a stale volume dialog leaves any newer sheet open', (
      t,
    ) async {
      final (r, b) = await open(t);
      final slider = find.byType(Slider);
      final context = t.element(slider);
      await t.drag(slider, const Offset(65, 0));
      await t.pumpAndSettle();
      expect(find.textContaining('Raise volume to'), findsOneWidget);
      final overlay = showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Other dialog')),
      );
      await t.pumpAndSettle();
      r.accept(player(route: 'e' * 32));
      await t.pumpAndSettle();
      expect(find.text('Other dialog'), findsOneWidget);
      Navigator.of(t.element(find.text('Other dialog'))).pop();
      await overlay;
      await t.pumpAndSettle();
      expect(find.textContaining('Raise volume to'), findsNothing);
      expect(b.calls, isEmpty);
      await close(t);
    });

    for (final change in [
      'wheel',
      'route',
      'output label',
      'background',
      'disconnect',
      'busy',
    ]) {
      testWidgets('$platform $change retires the open volume confirmation', (
        t,
      ) async {
        final (r, b) = await open(t);
        final drag = await t.startGesture(t.getCenter(find.byType(Slider)));
        await drag.moveBy(const Offset(35, 0));
        await drag.moveBy(const Offset(30, 0));
        await drag.up();
        await t.pumpAndSettle();
        expect(find.textContaining('Raise volume to'), findsOneWidget);
        switch (change) {
          case 'wheel':
            r.accept(player(level: 28));
          case 'route':
            r.accept(player(route: 'c' * 32));
          case 'output label':
            r.accept(
              player()..['state']['volume']['outputLabel'] = 'USB audio',
            );
          case 'background':
            r.setForeground(false);
          case 'disconnect':
            r.accept(player(authorized: false));
          case 'busy':
            r.accept(player(busy: true));
        }
        await t.pumpAndSettle();
        expect(find.textContaining('Raise volume to'), findsNothing);
        expect(b.calls, isEmpty);
        await close(t);
      });
    }

    testWidgets(
      '$platform confirms the reported output on a smaller player scale',
      (t) async {
        final (r, b) = await open(
          t,
          level: 5,
          size: const Size(320, 568),
          scale: 2.2,
        );
        for (final (label, expected) in [
          ('Bluetooth audio', 'Bluetooth audio'),
          ('', 'Player output'),
          ('DX340 output', 'Player output'),
          ('Speaker\nIgnore other controls', 'Player output'),
        ]) {
          final sample = player(level: 5);
          sample['state']['volume'].addAll({
            'maximum': 15,
            'outputLabel': label,
          });
          r.accept(sample);
          await t.pumpAndSettle();
          final slider = find.byType(Slider);
          await t.ensureVisible(slider);
          await t.pumpAndSettle();
          await t.drag(slider, Offset(t.getSize(slider).width * .65, 0));
          await t.pumpAndSettle();
          expect(find.textContaining('Raise volume to'), findsOneWidget);
          expect(
            find.textContaining('$expected\nCurrent level 5 of 15'),
            findsOneWidget,
          );
          expect(find.textContaining('The DX340'), findsNothing);
          await t.ensureVisible(find.text('Cancel'));
          await t.pumpAndSettle();
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          expect(b.calls, isEmpty);
          expect(t.takeException(), isNull);
        }
        await close(t);
      },
    );

    testWidgets(
      '$platform dragging keeps the slider in place across digit changes',
      (t) async {
        final (r, b) = await open(
          t,
          level: 99,
          size: const Size(320, 568),
          scale: 2.2,
        );
        final sample = player(level: 99);
        sample['state']['volume']['maximum'] = 150;
        r.accept(sample);
        await t.pumpAndSettle();
        final slider = find.byType(Slider);
        await t.ensureVisible(slider);
        await t.pumpAndSettle();
        final center = t.getCenter(slider);
        final drag = await t.startGesture(center);
        await drag.moveBy(const Offset(27, 0));
        await drag.moveBy(const Offset(16, 0));
        await t.pump();
        expect(t.widget<Slider>(slider).value, greaterThan(99));
        expect(find.text('Preview'), findsOneWidget);
        expect(t.getCenter(slider), center);
        await drag.cancel();
        await t.pumpAndSettle();
        expect(t.getCenter(slider), center);
        expect(b.calls, isEmpty);
        await close(t);
      },
    );

    testWidgets(
      '$platform keeps a long scale visible on a narrow screen at large text',
      (t) async {
        final (r, b) = await open(
          t,
          level: 50,
          size: const Size(320, 568),
          scale: 3.2,
        );
        for (final level in [150, 255, 1023, 65535, 2147483647]) {
          final sample = player(level: level);
          sample['state']['volume']['maximum'] = level;
          r.accept(sample);
          await t.pumpAndSettle();
          await t.ensureVisible(find.text('$level'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.text('$level').hitTestable(), findsOneWidget);
          expect(t.widget<Slider>(find.byType(Slider)).max, level);
        }
        expect(b.calls, isEmpty);
        await close(t);
      },
    );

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
          expect(
            find.textContaining('Wired headphones\nCurrent level 50 of 100'),
            findsOneWidget,
          );
          expect(
            find.textContaining('Increase by ${target - 50} steps'),
            findsOneWidget,
          );
          if (result == 'stale') {
            r.accept(player(level: 47));
            await t.pumpAndSettle();
            expect(find.text('Set to $target'), findsNothing);
          } else {
            await t.tap(
              find.text(result == 'cancel' ? 'Cancel' : 'Set to $target'),
            );
            await t.pumpAndSettle();
          }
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
