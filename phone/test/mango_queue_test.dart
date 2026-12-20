import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_test.dart' show FakeBridge, snapshot;

Json mangoQueue({
  int offset = 0,
  int count = 3,
  int total = 3,
  String source = Remote.mango,
  bool supported = true,
  bool skip = false,
  bool available = true,
  bool marked = true,
  String revision = '1',
  String output = 'a',
  bool loading = false,
}) {
  final d = snapshot(
    source: source,
    caps: {
      'canReadQueue': true,
      'canPlayNativeItem': true,
      'canPlayQueueItem': skip,
      'canPlayMangoQueue': supported,
      'continuousQueue': true,
      'canBrowse': true,
    },
  );
  d['state']['outputRevision'] = output * 32;
  d['state']['title'] = 'Current';
  d['state']['playing'] = false;
  d['state']['playbackState'] = 2;
  d['status'] = 'Queue loaded.';
  return d
    ..['queueRevision'] = revision * 64
    ..['queuePage'] = {
      'offset': offset,
      'total': total,
      'nextOffset': offset + count < total ? offset + count : null,
    }
    ..['queueLoading'] = loading
    ..['queue'] = [
      for (int n = offset + 1; n <= offset + count; n++)
        {
          'id': '$n',
          'title': n == 2 ? 'Unavailable' : 'Same track',
          if (marked) 'mangoPlayable': available && n != 2,
        },
    ];
}

Json markedQueue({int active = 3, int offset = 0, bool playing = true}) {
  final data = mangoQueue(offset: offset, total: offset + 3);
  String key(int ordinal) => ordinal.toRadixString(16).padLeft(32, '0');
  data['state']['title'] = ' Same track ';
  data['state']['mangoQueuePosition'] = active;
  data['state']['mangoTrackKey'] = key(active);
  data['state']['playing'] = playing;
  data['state']['playbackState'] = playing ? 3 : 2;
  for (final row in data['queue']) {
    row['mangoTrackKey'] = key(int.parse(row['id']));
  }
  return data;
}

void main() {
  test('current Mango song needs a live matching row and ordinal', () {
    final b = FakeBridge();
    final r = Remote(b);
    addTearDown(r.dispose);
    for (final d in [
      mangoQueue(),
      markedQueue()..['state']['title'] = 'New song',
      markedQueue()..['state']['mangoQueuePosition'] = '3',
      markedQueue()..['state']['mangoQueuePosition'] = 1,
      markedQueue()..['state']['mangoTrackKey'] = 'c' * 32,
      markedQueue()
        ..['state']['mangoTrackKey'] = 'x' * 32
        ..['queue'][2]['mangoTrackKey'] = 'x' * 32,
      markedQueue()..['queue'][2].remove('mangoTrackKey'),
      markedQueue()..['queue'][2]['mangoPlayable'] = false,
      markedQueue()..['queueLoading'] = true,
      markedQueue()..['state']['playing'] = false,
      markedQueue()..['state']['playbackState'] = 1,
      markedQueue()..['state']['capabilities']['canPlayMangoQueue'] = false,
      markedQueue()..['state']['source'] = Remote.appleMusic,
      markedQueue()..['authorized'] = false,
    ]) {
      r.accept(d);
      expect(List.generate(3, r.isCurrentMangoRow), everyElement(isFalse));
    }
    r.accept(markedQueue(active: 53, offset: 50));
    expect(r.isCurrentMangoRow(2), isTrue);
    expect(r.isCurrentMangoRow(-1), isFalse);
    expect(r.isCurrentMangoRow(3), isFalse);
    expect(b.calls, isEmpty);
  });
  test(
    'a checked Mango row sends its exact ordinal, revision and output',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge)..accept(mangoQueue());
      addTearDown(r.dispose);
      await r.enterTab(2);
      await r.playQueue(r.queue[1], revision: r.queueRevision);
      expect(bridge.calls, isEmpty);
      await r.playQueue(r.queue.last, revision: r.queueRevision);
      expect(bridge.calls.single.$2, {
        'type': 'PLAY_QUEUE_ITEM',
        'args': {
          'mode': 'mangoMediaId',
          'item': '3',
          'revision': '1' * 64,
          'outputRevision': 'a' * 32,
        },
      });
    },
  );

  test(
    'unchanged Apple queue replies still use the ordinary operation',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge)
        ..accept(
          mangoQueue(source: Remote.appleMusic, skip: true, marked: false),
        );
      addTearDown(r.dispose);
      await r.enterTab(2);
      await r.playQueue(r.queue.last, revision: r.queueRevision);
      expect(bridge.calls.single.$2['args'], {
        'item': '3',
        'revision': '1' * 64,
        'outputRevision': 'a' * 32,
      });
    },
  );

  test(
    'the checked mode requires exact live capabilities and a genuine row',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge);
      addTearDown(r.dispose);
      for (final d in [
        mangoQueue(source: Remote.appleMusic),
        mangoQueue(marked: false),
        mangoQueue(supported: false),
        mangoQueue(loading: true),
        mangoQueue(revision: 'g'),
        mangoQueue(output: 'g'),
        mangoQueue()..['state']['capabilities']['canPlayNativeItem'] = false,
        mangoQueue()..['state']['capabilities']['canReadQueue'] = false,
        mangoQueue()..['state'].remove('outputRevision'),
        mangoQueue()..['queue'][2]['id'] = '1',
        mangoQueue()..['queue'][2]['id'] = '03',
        mangoQueue()..['queue'][2]['id'] = 3,
        mangoQueue()..['queue'][2]['mangoPlayable'] = 1,
        mangoQueue()..['queue'][2]['title'] = ' ',
        mangoQueue()..['queuePage']['offset'] = 2,
        mangoQueue()..['queuePage']['total'] = 2,
        mangoQueue()..['queuePage']['total'] = 10001,
      ]) {
        r.accept(d);
        await r.enterTab(2);
        await r.playQueue(r.queue.last, revision: r.queueRevision);
      }
      r.accept(mangoQueue());
      final row = r.queue.last;
      await r.playQueue({
        ...row,
        'id': '2',
        'title': 'Unavailable',
      }, revision: r.queueRevision);
      r.accept(mangoQueue(revision: '3'));
      await r.playQueue(row, revision: '1' * 64);
      expect(bridge.calls, isEmpty);
    },
  );

  test('a duplicate ID cannot redirect a tap to another equal title', () async {
    final b = FakeBridge();
    final r = Remote(b);
    addTearDown(r.dispose);
    for (final source in [Remote.mango, Remote.appleMusic]) {
      final d = mangoQueue(
        source: source,
        supported: source == Remote.mango,
        marked: source == Remote.mango,
        skip: source == Remote.appleMusic,
      );
      d['queue'][2]['id'] = '1';
      r.accept(d);
      await r.enterTab(2);
      for (final index in [0, 2]) {
        expect(r.canSelectQueueRow(index), isFalse);
        await r.playQueue(r.queue[index], revision: r.queueRevision);
      }
    }
    expect(b.calls, isEmpty);
  });

  test(
    'a changed queue during the pending marker cancels before sending',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(mangoQueue());
      addTearDown(r.dispose);
      await r.enterTab(2);
      var replaced = false;
      r.addListener(() {
        if (r.busy && !replaced) {
          replaced = true;
          r.accept(mangoQueue(revision: '2'));
        }
      });
      await r.playQueue(r.queue.last, revision: r.queueRevision);
      expect(replaced, isTrue);
      expect(b.calls, isEmpty);
    },
  );

  test('a paged choice stays bound to its ordinal and latest flag', () async {
    final bridge = FakeBridge();
    final r = Remote(bridge)..accept(mangoQueue(count: 50, total: 53));
    addTearDown(r.dispose);
    await r.enterTab(2);
    await r.extendQueue();
    expect(bridge.calls.removeLast().$2['type'], 'GET_QUEUE');
    r.accept(mangoQueue(offset: 50, total: 53));
    expect(r.queue, hasLength(53));
    await r.playQueue(r.queue.last, revision: r.queueRevision);
    expect(bridge.calls.removeLast().$2['args']['item'], '53');
    final old = r.queue.last;
    r.accept(mangoQueue(offset: 50, total: 53, available: false));
    await r.playQueue(old, revision: r.queueRevision);
    expect(bridge.calls, isEmpty);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> show(WidgetTester t, Json page) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(390, 862);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(page);
      await t.pumpAndSettle();
      await t.tap(find.text('Queue').last);
      await t.pumpAndSettle();
      b.calls.clear();
      return (r, b);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets(
      '$platform marks a duplicate by position without shifting a held tap',
      (t) async {
        final (r, b) = await show(t, markedQueue());
        final title = find.text('Same track');
        expect(
          find.bySemanticsLabel(RegExp('track 3, current song playing')),
          findsOneWidget,
        );
        final bounds = [t.getRect(title.first), t.getRect(title.last)];
        final tap = await t.startGesture(bounds.last.center);
        r.accept(markedQueue(active: 1, playing: false));
        await t.pump();
        expect(
          find.bySemanticsLabel(RegExp('track 1, current song paused')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('current song playing')),
          findsNothing,
        );
        expect([t.getRect(title.first), t.getRect(title.last)], bounds);
        expect(b.calls, isEmpty);
        await tap.up();
        await t.pumpAndSettle();
        expect(b.calls.single.$2['args'], {
          'mode': 'mangoMediaId',
          'item': '3',
          'revision': '1' * 64,
          'outputRevision': 'a' * 32,
        });
        await done(t);
      },
    );

    testWidgets('$platform only checked rows show a selectable button', (
      t,
    ) async {
      final (r, b) = await show(t, mangoQueue());
      expect(find.textContaining('Read-only queue'), findsNothing);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Play queue track 3')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Queue track 2, read only')),
        findsOneWidget,
      );
      final position = t.getTopLeft(find.text('Same track').last);
      await t.tap(find.text('Unavailable'), warnIfMissed: false);
      expect(b.calls, isEmpty);
      await t.tap(find.text('Same track').last);
      await t.pumpAndSettle();
      expect(b.calls.single.$2['args']['item'], '3');
      r.accept(mangoQueue(available: false));
      await t.pumpAndSettle();
      expect(find.textContaining('Read-only queue'), findsOneWidget);
      expect(t.getTopLeft(find.text('Same track').last), position);
      await done(t);
    });

    testWidgets('$platform long ordinals fit at large text', (t) async {
      final (r, b) = await show(t, mangoQueue(offset: 9997, total: 10000));
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(320, 1190);
      await t.pumpAndSettle();
      expect(find.text('10000'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Same track').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Same track').last);
      expect(b.calls.single.$2['args']['item'], '10000');
      expect(r.canSelectQueueRow(2), isTrue);
      await done(t);
    });

    testWidgets('$platform one explicit refresh restores a stale queue', (
      t,
    ) async {
      final (r, b) = await show(t, mangoQueue());
      r.accept(
        mangoQueue()
          ..['status'] =
              'Queue changed. Refresh queue and choose the song again.'
          ..['queue'] = []
          ..['queuePage'] = {}
          ..['queueRevision'] = '',
      );
      await t.pumpAndSettle();
      expect(find.text('Same track'), findsNothing);
      expect(b.calls, isEmpty);
      await t.tap(find.text('Refresh queue').last);
      await t.pumpAndSettle();
      expect(b.calls.removeLast().$2['type'], 'GET_QUEUE');
      r.accept(mangoQueue(revision: '4'));
      await t.pumpAndSettle();
      expect(b.calls, isEmpty);
      await t.tap(find.text('Same track').first);
      expect(b.calls.single.$2['args']['revision'], '4' * 64);
      await done(t);
    });

    for (final redraw in [true, false]) {
      for (final kind in [
        'revision',
        'capability',
        'output',
        'marker',
        'reload',
      ]) {
        testWidgets(
          '$platform retires a held row across a transient $kind, redraw=$redraw',
          (t) async {
            final (r, b) = await show(t, mangoQueue());
            final finger = await t.startGesture(
              t.getCenter(find.text('Same track').last),
            );
            r.accept(switch (kind) {
              'revision' => mangoQueue(revision: '2'),
              'capability' => mangoQueue(supported: false),
              'output' => mangoQueue(output: 'b'),
              'marker' => mangoQueue(available: false),
              _ => mangoQueue(loading: true),
            });
            r.accept(mangoQueue());
            if (redraw) await t.pump();
            await finger.up();
            await t.pumpAndSettle();
            expect(b.calls, isEmpty);
            await t.tap(find.text('Same track').last);
            expect(b.calls.single.$2['args']['item'], '3');
            await done(t);
          },
        );
      }
    }
  }
}
