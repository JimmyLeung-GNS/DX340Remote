import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show apple, frame;
import 'continuous_library_test.dart' show directory;
import 'device_volume_test.dart' show command, player;
import 'mango_queue_test.dart' show mangoQueue;
import 'music_return_test.dart' show live;
import 'remote_test.dart' show FakeBridge;

Json _reading(
  String page, {
  int level = 30,
  String? route,
  String token = 'session-1',
  bool busy = false,
}) {
  final data = switch (page) {
    'Music' => live(directory(count: 24)),
    'Apple Music' => apple(frame: frame(section: 'Songs', count: 21)),
    _ => mangoQueue(count: 24, total: 24),
  };
  final sample = player(level: level, route: route, token: token);
  data['stateSampleId'] = sample['stateSampleId'];
  data['mutationPending'] = busy;
  data['state']['capabilities']['canAdjustVolume'] = true;
  data['state']['volume'] = sample['state']['volume'];
  data['state']['outputRevision'] = sample['state']['outputRevision'];
  data['state']['title'] = 'Evening Tide';
  data['state']['artist'] = 'Coastline';
  data['status'] = 'Player state refreshed.';
  return data;
}

final _show = find.byTooltip('Show player volume');
final _close = find.byTooltip('Close volume');
final _slider = find.byType(Slider);

Future<(Remote, FakeBridge)> _launch(
  WidgetTester t,
  TargetPlatform platform,
  String page, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final b = FakeBridge();
  final r = Remote(b);
  await t.pumpWidget(DX340App(remote: r));
  await t.pumpAndSettle();
  r.accept(_reading(page));
  await t.pump();
  final tab = page == 'Queue' ? 2 : 1;
  await t.tap(find.byKey(ValueKey('tab-$tab')).hitTestable().last);
  await t.pumpAndSettle();
  b.calls.clear();
  expect(r.canSetLevel, isFalse);
  expect(_show.hitTestable(), findsOneWidget);
  expect(t.getSize(_show).shortestSide, greaterThanOrEqualTo(48));
  return (r, b);
}

Future<void> _stop(WidgetTester t) async {
  expect(t.takeException(), isNull);
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final page in ['Music', 'Apple Music', 'Queue']) {
      testWidgets(
        '$platform adjusts the player from $page and keeps the list in place',
        (t) async {
          final (r, b) = await _launch(t, platform, page);
          final list = find
              .byType(Scrollable)
              .evaluate()
              .map((e) => (e as StatefulElement).state as ScrollableState)
              .firstWhere((s) => s.position.maxScrollExtent > 200);
          list.position.jumpTo(151);
          await t.pumpAndSettle();
          final offset = list.position.pixels;
          final previous = r.volumeGesture;
          expect(await r.setVolumeLevel(29, gesture: previous), isFalse);
          await t.tap(_show);
          await t.pumpAndSettle();
          expect(b.calls, isEmpty);
          expect(await r.setVolumeLevel(29, gesture: previous), isFalse);
          expect(t.widget<Slider>(_slider).value, 30);
          expect(find.text('Wired headphones').hitTestable(), findsOneWidget);
          await t.tap(find.byTooltip('Volume down'));
          await t.pumpAndSettle();
          expect(b.calls.single.$1, 'send');
          expect(b.calls.single.$2, command(30, 29));
          expect(find.text('Checking volume…'), findsOneWidget);
          expect(t.widget<Slider>(_slider).value, 30);
          r.accept(_reading(page, level: 29));
          await t.pumpAndSettle();
          expect(t.widget<Slider>(_slider).value, 29);
          await t.tap(find.byTooltip('Volume up'));
          await t.pumpAndSettle();
          expect(b.calls.last.$2, command(29, 30));
          r.accept(_reading(page));
          await t.pumpAndSettle();
          final last = r.volumeGesture;
          if (page == 'Queue') {
            await t.binding.handlePopRoute();
          } else {
            await t.tap(_close);
          }
          await t.pumpAndSettle();
          expect(_slider, findsNothing);
          expect(_show.hitTestable(), findsOneWidget);
          expect(list.position.pixels, offset);
          expect(r.canSetLevel, isFalse);
          expect(await r.setVolumeLevel(31, gesture: last), isFalse);
          expect(b.calls, hasLength(2));
          await _stop(t);
        },
      );
    }

    for (final change in [
      'route',
      'token',
      'home',
      'permission',
      'disconnect',
      'wheel',
    ]) {
      testWidgets('$platform interrupt a large volume increase on $change', (
        t,
      ) async {
        const page = 'Music';
        final (r, b) = await _launch(t, platform, page);
        await t.tap(_show);
        await t.pumpAndSettle();
        final drag = await t.startGesture(t.getCenter(_slider));
        await drag.moveBy(const Offset(35, 0));
        await drag.moveBy(const Offset(24, 0));
        await drag.up();
        await t.pumpAndSettle();
        expect(find.textContaining('Raise volume to'), findsOneWidget);
        final old = r.volumeGesture;
        switch (change) {
          case 'route':
            r.accept(_reading(page, route: 'b' * 32));
          case 'token':
            r.accept(_reading(page, token: 'other'));
          case 'home':
            r.setForeground(false);
            r.setForeground(true);
          case 'permission':
            r.accept(
              _reading(page)
                ..['state']['capabilities']['canAdjustVolume'] = false,
            );
          case 'disconnect':
            r.accept(_reading(page)..['authorized'] = false);
          case 'wheel':
            r.accept(_reading(page, level: 33));
        }
        if (change != 'wheel') r.accept(_reading(page));
        await t.pumpAndSettle();
        expect(find.textContaining('Raise volume to'), findsNothing);
        if (change == 'wheel') {
          expect(t.widget<Slider>(_slider).value, 33);
          await t.tap(_close);
          await t.pumpAndSettle();
        }
        expect(_slider, findsNothing);
        expect(await r.setVolumeLevel(31, gesture: old), isFalse);
        expect(r.canSetLevel, isFalse);
        expect(b.calls, isEmpty);
        await _stop(t);
      });
    }

    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      testWidgets('$platform $size large type leaves volume reachable', (
        t,
      ) async {
        final insets = FakeViewPadding(top: 24, bottom: 12);
        t.view.viewPadding = insets;
        t.view.padding = insets;
        final (r, b) = await _launch(
          t,
          platform,
          'Music',
          size: size,
          scale: 3.2,
        );
        await t.tap(_show);
        await t.pumpAndSettle();
        expect(_close.hitTestable(), findsOneWidget);
        expect(r.canSetLevel, isTrue);
        for (final direction in ['down', 'up']) {
          final button = find.byTooltip('Volume $direction');
          await t.ensureVisible(button);
          await t.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        }
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(_show.hitTestable(), findsOneWidget);
        expect(b.calls, isEmpty);
        await _stop(t);
      });
    }

    testWidgets('$platform uses the reported range and waits out busy state', (
      t,
    ) async {
      const page = 'Queue';
      final (r, b) = await _launch(t, platform, page);
      Json small(int level, {bool busy = false}) =>
          _reading(page, level: level, busy: busy)
            ..['state']['volume']['maximum'] = 15;
      r.accept(small(0, busy: true));
      await t.pumpAndSettle();
      await t.tap(_show);
      await t.pumpAndSettle();
      expect(t.widget<Slider>(_slider).onChanged, isNull);
      r.accept(small(0));
      await t.pumpAndSettle();
      final slider = t.widget<Slider>(_slider);
      expect(slider.max, 15);
      expect(slider.semanticFormatterCallback!(0), '0 of 15');
      await t.tap(find.byTooltip('Volume down'));
      await t.pumpAndSettle();
      expect(b.calls, isEmpty);
      await t.tap(find.byTooltip('Volume up'));
      await t.pumpAndSettle();
      expect(b.calls.single.$2, command(0, 1));
      r.accept(small(15));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Volume up'));
      await t.pumpAndSettle();
      expect(b.calls, hasLength(1));
      await t.tap(find.byTooltip('Volume down'));
      await t.pumpAndSettle();
      expect(b.calls.last.$2, command(15, 14));
      r.accept(_reading(page, level: 14));
      await t.pumpAndSettle();
      expect(_slider, findsNothing);
      expect(r.canSetLevel, isFalse);
      expect(b.calls, hasLength(2));
      await _stop(t);
    });

    testWidgets('$platform a held press cannot cross an output change', (
      t,
    ) async {
      const page = 'Apple Music';
      final (r, b) = await _launch(t, platform, page);
      await t.tap(_show);
      await t.pumpAndSettle();
      final down = await t.startGesture(
        t.getCenter(find.byTooltip('Volume up')),
      );
      final previous = r.volumeGesture;
      r.accept(_reading(page, route: 'c' * 32));
      await down.up();
      await t.pumpAndSettle();
      expect(_slider, findsNothing);
      await t.tap(_show);
      await t.pumpAndSettle();
      expect(r.canSetLevel, isTrue);
      expect(await r.setVolumeLevel(31, gesture: previous), isFalse);
      expect(b.calls, isEmpty);
      r.accept(_reading(page)..['state']['volume'].remove('levelToken'));
      await t.pumpAndSettle();
      expect(_slider, findsNothing);
      expect(_show, findsNothing);
      expect(b.calls, isEmpty);
      await _stop(t);
    });

    testWidgets('$platform one downward release and no replay on reconnect', (
      t,
    ) async {
      const page = 'Apple Music';
      final (r, b) = await _launch(t, platform, page);
      await t.tap(_show);
      await t.pumpAndSettle();
      await t.tapAt(t.getTopRight(_slider) - const Offset(13, -20));
      await t.pumpAndSettle();
      expect(b.calls, isEmpty);
      final drag = await t.startGesture(t.getCenter(_slider));
      await drag.moveBy(const Offset(-26, 0));
      await drag.moveBy(const Offset(-13, 0));
      await t.pump();
      expect(b.calls, isEmpty);
      await drag.up();
      await t.pumpAndSettle();
      final args = b.calls.single.$2;
      final level = args['args']['targetVolume'] as int;
      expect(level, lessThan(30));
      expect(args, command(30, level));
      r.accept(_reading(page)..['authorized'] = false);
      r.accept(_reading(page));
      await t.pumpAndSettle();
      expect(_slider, findsNothing);
      expect(b.calls, hasLength(1));
      await _stop(t);
    });

    testWidgets(
      '$platform one tap on a stale level can only request a reading',
      (t) async {
        const page = 'Queue';
        final (r, b) = await _launch(t, platform, page);
        r.setForeground(false);
        r.setForeground(true);
        await t.pumpAndSettle();
        await t.tap(_show);
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        expect(t.widget<Slider>(_slider).onChanged, isNull);
        await t.tap(find.byTooltip('Refresh volume'));
        await t.pumpAndSettle();
        expect(b.calls.single.$2['type'], 'GET_STATE');
        r.accept(_reading(page));
        await t.pumpAndSettle();
        expect(t.widget<Slider>(_slider).onChanged, isNotNull);
        await t.tap(_close);
        await t.pumpAndSettle();
        expect(b.calls, hasLength(1));
        await _stop(t);
      },
    );
  }
}
