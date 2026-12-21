import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

const names = [
  'First',
  'Second',
  'Third',
  'Fourth',
  'Fifth',
  'Sixth',
  'Seventh',
];

Json appleQueue({
  int from = 0,
  int now = 0,
  bool loading = false,
  bool pending = false,
  bool readable = true,
  bool playing = false,
  bool authorized = true,
  bool legacy = false,
  String epoch = 'a',
  String? live,
  String? title,
}) {
  final result = snapshot(
    source: Remote.appleMusic,
    epoch: epoch,
    authorized: authorized,
    mutation: pending,
    caps: {
      'canReadQueue': readable,
      'continuousQueue': true,
      'canPlayQueueItem': true,
      'canPlay': true,
      'canPause': true,
    },
  );
  result['state'].addAll({
    'title': title ?? names[now],
    'artist': 'Artist',
    'playbackState': playing ? 3 : 2,
    'playing': playing,
    'outputRevision': 'c' * 32,
    if (!legacy) 'appleQueueRevision': live ?? '$now' * 64,
    if (!legacy) 'appleQueueItem': '0',
  });
  return result
    ..['status'] = 'Queue loaded.'
    ..['queueLoading'] = loading
    ..['queueRevision'] = '$from' * 64
    ..['queuePage'] = {
      'offset': 0,
      'total': names.length - from,
      'nextOffset': null,
    }
    ..['queue'] = [
      for (var n = from; n < names.length; n++)
        {'id': '${n - from}', 'title': names[n]},
    ];
}

void main() {
  const read = (
    'send',
    <String, dynamic>{
      'type': 'GET_QUEUE',
      'args': {'offset': 0},
    },
  );
  void oneRead(FakeBridge b) {
    expect(b.calls.single.$1, read.$1);
    expect(b.calls.single.$2, read.$2);
  }

  testWidgets(
    'Apple reuses zero after a skip, update the queue once without replay',
    (t) async {
      final bridge = FakeBridge();
      final r = Remote(bridge)..accept(appleQueue());
      addTearDown(r.dispose);
      await r.enterTab(2);
      final tap = r.queueGesture;
      final before = r.queueRevision;
      final third = r.queue[2];
      await r.playQueue(third, revision: before, gesture: tap);
      expect(bridge.calls.single.$2['type'], 'PLAY_QUEUE_ITEM');
      bridge.calls.clear();
      r.accept(appleQueue(now: 2, pending: true));
      expect(r.queueGesture, isNot(same(tap)));
      expect(r.canSelectQueueRow(2), isFalse);
      await t.pump(const Duration(seconds: 1));
      expect(bridge.calls, isEmpty);
      r.accept(appleQueue(now: 2, playing: true));
      await r.playQueue(third, revision: before);
      for (var i = 0; i < 7; i++) {
        r.accept(appleQueue(now: 2, playing: true));
        await t.pump(const Duration(milliseconds: 200));
      }
      oneRead(bridge);
      r.accept(appleQueue(now: 2, loading: true));
      r.accept(appleQueue(from: 2, now: 2));
      expect(r.canSelectQueueRow(2), isTrue);
      expect(r.queue.length, 5);
      expect(r.queue.first['title'], 'Third');
      await r.playQueue(third, revision: before, gesture: tap);
      await t.pump(const Duration(seconds: 12));
      oneRead(bridge);
      await r.playQueue(
        r.queue[2],
        revision: r.queueRevision,
        gesture: r.queueGesture,
      );
      expect(bridge.calls, hasLength(2));
      expect(bridge.calls.last.$2, {
        'type': 'PLAY_QUEUE_ITEM',
        'args': {'item': '2', 'revision': '2' * 64, 'outputRevision': 'c' * 32},
      });
    },
  );

  testWidgets(
    'No queue reads off tab, on background return or after reauthorization',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b)..accept(appleQueue());
      addTearDown(r.dispose);
      r.accept(appleQueue(now: 2));
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, isEmpty);
      expect(r.canSelectQueueRow(0), isFalse);
      await r.enterTab(2);
      await t.pump(const Duration(seconds: 1));
      oneRead(b);
      r.accept(appleQueue(from: 2, now: 2));
      b.calls.clear();
      r.accept(appleQueue(from: 2, now: 3));
      r.setForeground(false);
      r.setForeground(true);
      r.accept(appleQueue(from: 2, now: 3));
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, isEmpty);
      await r.enterTab(0);
      await r.enterTab(2);
      await t.pump(const Duration(seconds: 1));
      oneRead(b);
      b.calls.clear();
      r.accept(appleQueue(from: 3, now: 3));
      r.accept(appleQueue(from: 3, now: 4));
      r.accept(appleQueue(from: 3, now: 4, authorized: false));
      r.accept(appleQueue(from: 3, now: 4));
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, isEmpty);
    },
  );

  testWidgets(
    'Refresh stops on losing the queue, source or tab before dispatch',
    (t) async {
      for (final stop in [
        'navigate',
        'missing',
        'scope',
        'mango',
        'dispose',
        'reset',
      ]) {
        final b = FakeBridge();
        final r = Remote(b)..accept(appleQueue());
        await r.enterTab(2);
        r.accept(appleQueue(now: 2));
        switch (stop) {
          case 'navigate':
            await r.enterTab(0);
          case 'missing':
            r.accept(appleQueue(now: 2, readable: false));
          case 'scope':
            r.accept(appleQueue(now: 2, epoch: 'b'));
          case 'mango':
            r.accept(snapshot(source: Remote.mango));
          case 'dispose':
            r.dispose();
          case 'reset':
            r.accept(appleQueue());
        }
        await t.pump(const Duration(seconds: 1));
        expect(b.calls, isEmpty, reason: stop);
        if (stop != 'dispose') r.dispose();
      }
    },
  );

  testWidgets('An unchanged, absent or malformed hint never polls', (t) async {
    final b = FakeBridge();
    final r = Remote(b)..accept(appleQueue());
    addTearDown(r.dispose);
    await r.enterTab(2);
    for (final data in [
      appleQueue(legacy: true),
      appleQueue(playing: true),
      appleQueue(title: 'New metadata'),
      appleQueue(live: 'broken'),
    ]) {
      r.accept(data);
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, isEmpty);
    }
    expect(r.canSelectQueueRow(0), isFalse);
    r.accept(appleQueue(legacy: true));
    expect(r.canSelectQueueRow(0), isTrue);
  });

  testWidgets('A slow or failed check never causes a read loop', (t) async {
    final b = FakeBridge();
    final r = Remote(b)..accept(appleQueue());
    addTearDown(r.dispose);
    await r.enterTab(2);
    r.accept(appleQueue(now: 2));
    r.accept(appleQueue(now: 3));
    r.accept(appleQueue(now: 4));
    await t.pump(const Duration(seconds: 1));
    oneRead(b);
    r.accept(appleQueue(now: 4, loading: true));
    await t.pump(const Duration(seconds: 14));
    for (var i = 0; i < 3; i++) {
      r.accept(appleQueue(now: 4)..['status'] = 'Reply timed out.');
      await t.pump(const Duration(seconds: 1));
    }
    oneRead(b);
    expect(r.canSelectQueueRow(0), isFalse);
    await r.readQueue();
    expect(b.calls, hasLength(2));
  });

  testWidgets(
    'An empty queue can become playable and page changes wait for a live read',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      Json empty(int now) => appleQueue(now: now)
        ..['queue'] = []
        ..['queuePage'] = {'offset': 0, 'total': 0, 'nextOffset': null};
      r.accept(empty(0));
      await r.enterTab(2);
      r.accept(empty(2));
      await t.pump(const Duration(seconds: 1));
      oneRead(b);
      r.accept(appleQueue(from: 2, now: 2));
      r.accept(
        appleQueue(from: 2, now: 3)
          ..['queuePage'] = {'offset': 0, 'total': 6, 'nextOffset': 5},
      );
      expect(r.canExtendQueue, isFalse);
      expect(await r.readQueue(5), isFalse);
      oneRead(b);
      r.accept(appleQueue(from: 2, now: 3, loading: true));
      await t.pump(const Duration(seconds: 1));
      oneRead(b);
      r.accept(appleQueue(from: 2, now: 4));
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, hasLength(2));
      expect(b.calls.last.$2, read.$2);
    },
  );

  testWidgets(
    'A notification at dispatch cannot move a queue request to a different tab',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b)..accept(appleQueue());
      addTearDown(r.dispose);
      await r.enterTab(2);
      r.accept(appleQueue(now: 2));
      r.addListener(() {
        if (r.queueLoading) r.restoreTab(0);
      });
      await t.pump(const Duration(seconds: 1));
      expect(b.calls, isEmpty);
    },
  );

  test(
    'Only an exact public ID and matching display state can mark a row',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(appleQueue());
      addTearDown(r.dispose);
      expect(r.isCurrentAppleRow(0), isTrue);
      expect(r.isCurrentAppleRow(1), isFalse);
      for (final data in [
        appleQueue()..['state']['playing'] = true,
        appleQueue()..['state']['playbackState'] = 1,
        appleQueue()..['state']['appleQueueItem'] = '-1',
        appleQueue()..['state']['appleQueueItem'] = 0,
        appleQueue()..['state']['appleQueueItem'] = '00',
        appleQueue()..['state']['appleQueueItem'] = '1',
        appleQueue()..['queue'][2]['id'] = '0',
        appleQueue()..['queuePage']['total'] = 2,
        appleQueue(title: 'Other'),
        appleQueue(authorized: false),
        appleQueue(legacy: true),
        appleQueue(readable: false),
        appleQueue(loading: true),
      ]) {
        r.accept(data);
        expect(r.isCurrentAppleRow(0), isFalse);
      }
      r.accept(appleQueue(readable: false));
      await r.playQueue(r.queue.first, revision: r.queueRevision);
      expect(b.calls, isEmpty);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform large text keeps old Apple rows in place during a refresh',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(320, 1190);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(appleQueue());
        await t.pumpAndSettle();
        await t.tap(find.text('Queue').last);
        t.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        b.calls.clear();
        final second = find.descendant(
          of: find.byType(ListView),
          matching: find.text('Second'),
        );
        final position = t.getTopLeft(second);
        r.accept(appleQueue(now: 2));
        await t.pump();
        expect(find.text('Updating queue…'), findsOneWidget);
        expect(t.getTopLeft(second), position);
        await t.pump(const Duration(seconds: 1));
        r.accept(appleQueue(now: 2, loading: true));
        await t.pump();
        expect(t.getTopLeft(second), position);
        r.accept(appleQueue(now: 2));
        await t.pumpAndSettle();
        expect(find.text('Queue changed.'), findsOneWidget);
        expect(t.getTopLeft(second), position);
        await t.tap(second);
        await t.pumpAndSettle();
        oneRead(b);
        await t.tap(find.byKey(const ValueKey('tab-2')).last);
        await t.pumpAndSettle();
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, read.$2);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform Apple queue marker, held gesture and stable loading bounds',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(390, 862);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(appleQueue());
        await t.pumpAndSettle();
        await t.tap(find.text('Queue').last);
        await t.pumpAndSettle();
        b.calls.clear();
        expect(
          find.bySemanticsLabel(RegExp('current song paused')),
          findsOneWidget,
        );
        final third = find.descendant(
          of: find.byType(ListView),
          matching: find.text('Third'),
        );
        final old = t.getRect(third);
        final gesture = await t.startGesture(old.center);
        r.accept(appleQueue(now: 2));
        await t.pump();
        expect(find.bySemanticsLabel(RegExp('current song')), findsNothing);
        expect(t.getRect(third), old);
        await t.pump(const Duration(seconds: 1));
        r.accept(appleQueue(now: 2, loading: true));
        await t.pump();
        expect(t.getRect(third), old);
        r.accept(appleQueue(from: 2, now: 2, playing: true));
        await t.pump();
        await gesture.up();
        await t.pumpAndSettle();
        oneRead(b);
        expect(find.text('First'), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp('current song playing')),
          findsOneWidget,
        );
        r.accept(appleQueue(from: 2, now: 2, title: 'Other'));
        await t.pump();
        expect(find.bySemanticsLabel(RegExp('current song')), findsNothing);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
