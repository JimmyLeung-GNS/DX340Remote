import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_queue_test.dart' show appleQueue;
import 'mango_queue_test.dart' show mangoQueue, markedQueue;
import 'remote_test.dart' show FakeBridge;

const later = Duration(milliseconds: 450);

void main() {
  (Remote, FakeBridge) start(Json data) {
    final b = FakeBridge();
    final r = Remote(b)
      ..accept(data)
      ..restoreTab(2);
    addTearDown(r.dispose);
    r.startQueueSearch(r.queueLocation!);
    return (r, b);
  }

  Json segment(int offset, {bool loading = false, int total = 310}) =>
      mangoQueue(
        count: (total - offset).clamp(0, 50),
        offset: offset,
        total: total,
        loading: loading,
      );
  void checkOffset(FakeBridge b, int n) {
    expect(b.calls.last.$1, 'send');
    expect(b.calls.last.$2, {
      'type': 'GET_QUEUE',
      'args': {'offset': n, 'revision': '1' * 64},
    });
  }

  testWidgets(
    'name batches are bounded and ask only for offsets, never the query',
    (t) async {
      final (r, b) = start(segment(0));
      final loc = r.queueLocation!;
      r.editQueueSearch(loc, 'private');
      await t.pump(const Duration(milliseconds: 390));
      r.editQueueSearch(loc, 'private name');
      await t.pump(const Duration(milliseconds: 390));
      expect(b.calls, isEmpty);
      await t.pump(later);
      final filter = r.queueFilter;
      for (int i = 1; i <= 4; i++) {
        expect(b.calls, hasLength(i));
        checkOffset(b, i * 50);
        expect(r.queueLoading, isTrue);
        expect(r.canExtendQueue, isFalse);
        r.accept(segment((i - 1) * 50, loading: true));
        r.accept(segment(i * 50));
        r.accept(segment(i * 50));
        await t.pump();
      }
      expect(r.queue, hasLength(250));
      expect(r.readingQueueNames, isFalse);
      expect(r.queueQuery, 'private name');
      await t.pump(later);
      expect(b.calls, hasLength(4));
      final more = r.readQueueNames(loc, filter);
      await t.pump();
      checkOffset(b, 250);
      r.accept(segment(250));
      await t.pump();
      checkOffset(b, 300);
      r.accept(segment(300));
      await more;
      expect(r.queue, hasLength(310));
      expect(r.queueNextOffset, isNull);
      expect(r.queueLocation, same(loc));
      expect(b.calls, hasLength(6));
      await r.playQueue(
        r.queue.last,
        revision: r.queueRevision,
        gesture: r.queueGesture,
      );
      expect(b.calls.last.$2['args']['item'], '310');
    },
  );

  testWidgets(
    'edits share a delayed page, only the latest filter may continue',
    (t) async {
      final (r, b) = start(segment(0));
      final loc = r.queueLocation!;
      r.editQueueSearch(loc, 'old');
      final old = r.queueFilter;
      await t.pump(later);
      r.editQueueSearch(loc, 'new');
      await t.pump(later);
      await r.readQueueNames(loc, old);
      expect(b.calls, hasLength(1));
      r.accept(segment(50));
      await t.pump();
      checkOffset(b, 100);
      expect(b.calls, hasLength(2));
      r.editQueueSearch(loc, ' ');
      r.accept(segment(100));
      await t.pump(later);
      expect(r.queue, hasLength(150));
      expect(r.readingQueueNames, isFalse);
      expect(b.calls, hasLength(2));
    },
  );

  for (final interruption in [
    'background',
    'disconnect',
    'tab',
    'revision',
    'close',
    'missing',
    'different player',
    'reordered',
    'capability',
  ]) {
    testWidgets('queue search stops on $interruption and retires old reads', (
      t,
    ) async {
      final (r, b) = start(segment(0));
      final loc = r.queueLocation!;
      r.editQueueSearch(loc, 'test');
      final old = r.queueFilter;
      await t.pump(later);
      checkOffset(b, 50);
      switch (interruption) {
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'disconnect':
          r.accept(segment(0)..['authorized'] = false);
        case 'tab':
          await r.enterTab(0);
        case 'revision':
          r.accept(segment(0)..['queueRevision'] = '2' * 64);
        case 'close':
          r.closeQueueSearch(loc);
        case 'missing':
          r.accept(segment(0)..['queuePage'] = {});
        case 'different player':
          r.accept(segment(0)..['state']['sourceEpoch'] = 'b');
        case 'reordered':
          r.accept(segment(0)..['queue'][0]['title'] = 'Changed');
        case 'capability':
          r.accept(
            segment(0)..['state']['capabilities']['canReadQueue'] = false,
          );
      }
      expect(r.searchingQueue, isFalse);
      r.accept(segment(50));
      await t.pump(later);
      expect(r.queueQuery, isEmpty);
      expect(r.readingQueueNames, isFalse);
      r.editQueueSearch(loc, 'old');
      await r.readQueueNames(loc, old);
      await t.pump(later);
      expect(b.calls, hasLength(1));
    });
  }

  testWidgets('a timeout stops the batch and leaves a fresh search possible', (
    t,
  ) async {
    final (r, b) = start(segment(0));
    final loc = r.queueLocation!;
    r.editQueueSearch(loc, 'late');
    await t.pump(later);
    await t.pump(const Duration(seconds: 14));
    expect(b.calls, hasLength(1));
    expect(r.readingQueueNames, isFalse);
    expect(r.queueLoading, isFalse);
    expect(r.queue, hasLength(50));
    expect(r.queueQuery, 'late');
    r.editQueueSearch(loc, 'new');
    await t.pump(later);
    expect(b.calls, hasLength(2));
    checkOffset(b, 50);
    r.closeQueueSearch(loc);
    r.accept(segment(50));
    await t.pump();
    expect(b.calls, hasLength(2));
  });

  testWidgets('a synchronous close before dispatch sends no queue request', (
    t,
  ) async {
    final (r, b) = start(segment(0));
    final loc = r.queueLocation!;
    r.editQueueSearch(loc, 'target');
    r.addListener(() {
      if (r.readingQueueNames && r.queueLoading) r.closeQueueSearch(loc);
    });
    await t.pump(later);
    expect(b.calls, isEmpty);
    expect(r.searchingQueue, isFalse);
    expect(r.queueLoading, isFalse);
    expect(r.queue, hasLength(50));
  });

  test(
    'incomplete, detached and malformed queue pages never offer a search',
    () {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      for (final bad in [
        mangoQueue(count: 0, total: 0),
        segment(50),
        segment(0)..['queuePage']['total'] = 10001,
        segment(0)..['queuePage']['nextOffset'] = 51,
        segment(0)..['queuePage']['nextOffset'] = null,
        segment(0)..['queuePage']['offset'] = null,
        segment(0)..['state']['capabilities']['continuousQueue'] = false,
        segment(0)..['queueRevision'] = '',
        appleQueue(now: 1),
        appleQueue(authorized: false),
      ]) {
        r.accept(bad);
        expect(r.queueLocation, isNull);
      }
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> show(WidgetTester t, Json data) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(390, 862);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(data);
      await t.pumpAndSettle();
      await t.tap(find.text('Queue').last);
      await t.pumpAndSettle();
      b.calls.clear();
      return (r, b);
    }

    Future<void> search(WidgetTester t, String query) async {
      await t.tap(find.byTooltip('Search queue'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(EditableText), query);
      await t.pumpAndSettle();
    }

    if (platform == TargetPlatform.iOS) {
      testWidgets('iPhone clear keeps queue search separate from Cancel', (
        t,
      ) async {
        final (r, b) = await show(t, appleQueue());
        await search(t, 'Second');
        final clear = find.bySemanticsLabel('Clear search');
        expect(clear, findsOneWidget);
        expect(t.getSize(clear).shortestSide, greaterThanOrEqualTo(44));
        await t.tap(clear);
        await t.pumpAndSettle();
        expect(r.queueQuery, isEmpty);
        expect(r.searchingQueue, isTrue);
        expect(clear, findsNothing);
        expect(find.byTooltip('Close queue search'), findsOneWidget);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets(
      '$platform refresh stays in the toolbar without moving a stale song',
      (t) async {
        final (r, b) = await show(t, appleQueue());
        final refresh = find.bySemanticsLabel('Refresh queue');
        expect(find.text('Refresh queue'), findsNothing);
        expect(refresh, findsOneWidget);
        final pos = t.getTopLeft(find.text('Second'));
        await t.tap(refresh);
        await t.pump();
        expect(b.calls.removeLast().$2, {
          'type': 'GET_QUEUE',
          'args': {'offset': 0},
        });
        r.accept(appleQueue(loading: true));
        await t.pump();
        expect(t.getTopLeft(find.text('Second')), pos);
        r.accept(appleQueue(now: 2));
        await t.pump();
        expect(find.byTooltip('Search queue'), findsNothing);
        expect(t.getTopLeft(find.text('Second')), pos);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets(
      '$platform duplicate songs keep their original numbers, marker and checked IDs',
      (t) async {
        final (r, b) = await show(t, markedQueue());
        final before = t.getTopLeft(find.text('Same track').last);
        await search(t, ' SaME ');
        expect(
          find.text('Cancel'),
          platform == TargetPlatform.iOS ? findsOneWidget : findsNothing,
        );
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(find.text('2 matches · 3 checked'), findsOneWidget);
        expect(find.text('Unavailable'), findsNothing);
        expect(find.text('Same track'), findsNWidgets(2));
        expect(
          find.bySemanticsLabel(
            RegExp('Play queue track 3, current song playing'),
          ),
          findsOneWidget,
        );
        expect(b.calls, isEmpty);
        await t.tap(find.text('Same track').last);
        await t.pumpAndSettle();
        expect(b.calls.single.$2, {
          'type': 'PLAY_QUEUE_ITEM',
          'args': {
            'item': '3',
            'mode': 'mangoMediaId',
            'outputRevision': 'a' * 32,
            'revision': '1' * 64,
          },
        });
        await t.tap(find.byTooltip('Close queue search'));
        await t.pumpAndSettle();
        expect(find.byType(EditableText), findsNothing);
        expect(t.getTopLeft(find.text('Same track').last), before);
        expect(b.calls, hasLength(1));
        await done(t);
      },
    );

    testWidgets('$platform read-only match and no match cannot play a song', (
      t,
    ) async {
      final (_, b) = await show(t, mangoQueue());
      await search(t, 'unavailable');
      expect(
        find.bySemanticsLabel(RegExp('Queue track 2, read only')),
        findsOneWidget,
      );
      await t.tap(find.text('Unavailable'), warnIfMissed: false);
      await t.enterText(find.byType(EditableText), 'absent');
      await t.pumpAndSettle();
      expect(find.text('No matches · 3 checked'), findsOneWidget);
      expect(b.calls, isEmpty);
      await done(t);
    });

    testWidgets(
      '$platform Apple Music retains original offset and rows retire on a live skip',
      (t) async {
        final (r, b) = await show(t, appleQueue());
        await search(t, 'THIR');
        expect(find.text('3'), findsOneWidget);
        await t.tap(find.text('Third'));
        await t.pumpAndSettle();
        expect(b.calls.removeLast().$2, {
          'type': 'PLAY_QUEUE_ITEM',
          'args': {
            'item': '2',
            'outputRevision': 'c' * 32,
            'revision': '0' * 64,
          },
        });
        final finger = await t.startGesture(t.getCenter(find.text('Third')));
        r.accept(appleQueue(now: 2));
        await t.pump();
        await finger.up();
        await t.pump(later);
        expect(find.byType(EditableText), findsNothing);
        expect(b.calls.single.$2, {
          'type': 'GET_QUEUE',
          'args': {'offset': 0},
        });
        r.accept(appleQueue(now: 2, from: 2));
        await t.pumpAndSettle();
        expect(find.text('Fifth'), findsOneWidget);
        expect(find.byTooltip('Search queue'), findsOneWidget);
        expect(b.calls, hasLength(1));
        await done(t);
      },
    );
    testWidgets(
      '$platform filtered list has one count and keeps large titles accessible',
      (t) async {
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final data = mangoQueue()
          ..['queue'][2]['title'] = '風のたより · Live in Tokyo — Remastered';
        final (_, b) = await show(t, data);
        t.view.physicalSize = const Size(320, 715);
        await t.pumpAndSettle();
        await search(t, 'たよ');
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(find.text('Refresh queue'), findsNothing);
        expect(find.textContaining('Queue items'), findsNothing);
        final hit = find.textContaining('風のたより');
        expect(hit.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(hit);
        await t.pump();
        expect(b.calls.single.$2['args']['item'], '3');
        await done(t);
      },
    );

    testWidgets(
      '$platform result on page three remains numbered and a new query starts at the top',
      (t) async {
        final (r, b) = await show(t, segment(0, total: 101));
        await t.tap(find.byTooltip('Search queue'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(EditableText), 'NighT');
        await t.pump(later);
        checkOffset(b, 50);
        expect(b.calls, hasLength(1));
        r.accept(segment(50, total: 101));
        await t.pump();
        checkOffset(b, 100);
        r.accept(
          segment(100, total: 101)..['queue'][0]['title'] = 'Night walk',
        );
        await t.pumpAndSettle();
        expect(find.text('1 match · 101 checked'), findsOneWidget);
        expect(find.text('101'), findsOneWidget);
        await t.tap(find.text('Night walk'));
        await t.pumpAndSettle();
        expect(b.calls.removeLast().$2['args']['item'], '101');
        await t.enterText(find.byType(EditableText), 'same');
        await t.pumpAndSettle();
        await t.drag(find.text('Same track').at(2), const Offset(0, -960));
        await t.pumpAndSettle();
        expect(find.text('1').hitTestable(), findsNothing);
        await t.enterText(find.byType(EditableText), 'track');
        await t.pumpAndSettle();
        expect(find.text('1').hitTestable(), findsOneWidget);
        expect(b.calls, hasLength(2));
        await done(t);
      },
    );

    for (final transition in ['edit', 'output', 'back', 'replace']) {
      if (platform == TargetPlatform.iOS && transition == 'back') continue;
      testWidgets('$platform held queue result retires after $transition', (
        t,
      ) async {
        final (r, b) = await show(t, mangoQueue());
        await search(t, 'same');
        final finger = await t.startGesture(
          t.getCenter(find.text('Same track').last),
        );
        switch (transition) {
          case 'edit':
            await t.enterText(find.byType(EditableText), 'sa');
            await t.enterText(find.byType(EditableText), 'same');
          case 'output':
            r.accept(mangoQueue(output: 'b'));
            r.accept(mangoQueue());
          case 'back':
            await t.binding.handlePopRoute();
          case 'replace':
            r.accept(mangoQueue(revision: '2'));
        }
        await t.pump();
        await finger.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        expect(
          find.text('Unavailable'),
          ['replace', 'back'].contains(transition)
              ? findsOneWidget
              : findsNothing,
        );
        await done(t);
      });
    }
  }
}
