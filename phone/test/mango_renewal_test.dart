import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

Json mango({
  int frame = 1,
  bool failure = false,
  bool pending = false,
  bool native = false,
}) {
  final view = snapshot(
    source: 'com.ibasso.music',
    mutation: pending,
    caps: {
      'canBrowse': true,
      'canBrowseFolders': true,
      'canPlayItem': true,
      'browseMode': 'direct',
    },
    library: {
      'uiAssisted': !native,
      'revision': 'frame-$frame',
      'parent': 'mango-ui:$frame:scroll',
      'requestedParent': 'previous',
      'page': 1,
      if (frame > 1) ...{
        'viewRevision': 'frame-1',
        'viewParent': 'mango-ui:1:scroll',
      },
      if (!native) 'backId': 'mango-ui:$frame:back',
      'items': [
        for (var i = 1; i <= 12; i++)
          {
            'id': 'mango-ui:$frame:$i',
            'title': 'Track $i',
            'playable': true,
            'subtitle': 'Artist',
          },
      ],
    },
  );
  view['mangoStopped'] = failure;
  view['status'] = failure
      ? 'Mango stopped. Try Local folders or refresh Mango’s music index.'
      : 'Connected to player';
  (view['state'] as Json)['playbackState'] = failure ? 1 : 2;
  return view;
}

void main() {
  test('merely seeing old track information never opens the player', () async {
    final bridge = FakeBridge();
    final remote = Remote(bridge);
    addTearDown(remote.dispose);
    final data = mango(failure: true, native: true);
    remote.accept(data);
    expect(remote.offerLocalFolders, isTrue);
    await remote.localFolders('former scope');
    for (final status in [
      'source',
      'playbackState',
      'grant',
      'authorization',
      'pending',
      'assisted',
      'stale',
    ]) {
      final sample = mango(failure: true, native: true);
      final state = sample['state'] as Json;
      switch (status) {
        case 'source':
          state['source'] = 'com.apple.android.music';
        case 'playbackState':
          state['playbackState'] = 3;
        case 'grant':
          (state['capabilities'] as Json)['canBrowseFolders'] = false;
        case 'authorization':
          sample['authorized'] = false;
        case 'pending':
          sample['mutationPending'] = true;
        case 'assisted':
          (sample['library'] as Json)['uiAssisted'] = true;
        case 'stale':
          (sample['library'] as Json)['invalidated'] = true;
      }
      remote.accept(sample);
      await remote.localFolders(remote.scope);
    }
    expect(bridge.calls, isEmpty);
  });

  test('a selection marker belongs to one operation and one page', () async {
    for (final change in [
      'source',
      'revision',
      'expired',
      'done',
      'lost',
      'cancel',
      'bridge',
    ]) {
      final bridge = FakeBridge();
      final remote = Remote(bridge);
      addTearDown(remote.dispose);
      remote.accept(mango());
      final first = objects(remote.library['items']).first;
      final second = objects(remote.library['items'])[1];
      Future<void> select(Json item) =>
          remote.playItem(item, revision: 'frame-1', sourceScope: remote.scope);
      bool marked(Json item) =>
          remote.waitingForRow(queue: false, id: item['id']);
      final hold = bridge.pending = Completer<dynamic>();
      final action = select(first);
      expect(marked(first), isTrue);
      await select(second);
      expect(marked(second), isFalse);
      expect(bridge.calls, hasLength(1));
      remote.accept(mango(pending: true));
      hold.complete();
      await action;
      expect(marked(first), isTrue);
      expect(remote.waitingForRow(queue: true, id: first['id']), isFalse);
      final next = mango(pending: true);
      switch (change) {
        case 'source':
          next['state']['sourceEpoch'] = 'b';
        case 'revision':
          next['library']['revision'] = 'other';
        case 'expired':
          next['library']['invalidated'] = true;
        case 'done':
          next['mutationPending'] = false;
        case 'lost':
          next['authorized'] = false;
        case 'cancel':
          await remote.cancelConnection();
        case 'bridge':
          next['bridgeVersion'] = 0;
      }
      remote.accept(next);
      remote.accept(mango(pending: true));
      expect(marked(first), isFalse, reason: change);
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final scale in [1.0, 2.5]) {
      Future<(FakeBridge, Remote)> start(WidgetTester tester, Json page) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(385, 850);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        remote.accept(page);
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        bridge.calls.clear();
        return (bridge, remote);
      }

      testWidgets(
        '$platform $scale shows one acknowledgement on the chosen row until renewal',
        (tester) async {
          final (bridge, remote) = await start(tester, mango());
          final row = find.text('Track 1');
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          final rect = tester.getRect(row);
          final hold = bridge.pending = Completer<dynamic>();
          await tester.tap(row);
          remote.accept(
            mango(pending: true)..['status'] = 'Waiting for source…',
          );
          hold.complete();
          await tester.pumpAndSettle();
          final marker = find.byIcon(Icons.hourglass_top);
          expect(marker, findsOneWidget);
          expect(
            find.text(scale > 1.75 ? 'Working…' : 'Waiting for the player…'),
            findsOneWidget,
          );
          expect(find.text('Waiting for source…'), findsNothing);
          expect(find.textContaining('Keep the player awake'), findsNothing);
          expect(tester.getRect(row), rect);
          await tester.tap(row, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(bridge.calls.single.$2['args']['item'], 'mango-ui:1:1');
          remote.accept(mango(frame: 2));
          await tester.pumpAndSettle();
          expect(marker, findsNothing);
          expect(find.textContaining('Keep the player awake'), findsOneWidget);
          expect(tester.getRect(row), rect);
          final failure = mango(frame: 2);
          failure['status'] =
              'Mango didn’t confirm this track. Check what’s playing.';
          failure['library']['invalidated'] = true;
          remote.accept(failure);
          await tester.pumpAndSettle();
          expect(find.text(failure['status']), findsOneWidget);
          expect(tester.getRect(row), rect);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
      testWidgets(
        '$platform $scale fresh IDs retain the scroll offset and retire a held tap',
        (tester) async {
          final (bridge, remote) = await start(tester, mango());
          final scroll = tester.state<ScrollableState>(
            find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          );
          final row = find.text('Track 12');
          await tester.scrollUntilVisible(
            row,
            300,
            scrollable: find.byWidget(scroll.widget),
          );
          await tester.pumpAndSettle();
          expect(row.hitTestable(), findsOneWidget);
          final origin = tester.getTopLeft(row);
          final gesture = await tester.startGesture(tester.getCenter(row));
          remote.accept(mango(pending: true));
          await tester.pump();
          remote.accept(mango(frame: 2));
          await tester.pumpAndSettle();
          await gesture.up();
          await tester.pumpAndSettle();
          expect(bridge.calls, isEmpty);
          expect(tester.getTopLeft(row), origin);
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(bridge.calls.single.$1, 'send');
          expect(bridge.calls.single.$2, {
            'type': 'PLAY_ITEM',
            'args': {'item': 'mango-ui:2:12', 'revision': 'frame-2'},
          });
          remote.accept(mango(frame: 3));
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(row), origin);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );

      testWidgets(
        '$platform $scale a native stop offers a read-only way out without moving the first row',
        (tester) async {
          final (bridge, remote) = await start(tester, mango(native: true));
          final row = find.text('Track 1');
          final origin = tester.getTopLeft(row);
          remote.accept(mango(native: true, failure: true));
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(row), origin);
          expect(find.textContaining('Mango stopped'), findsOneWidget);
          expect(bridge.calls, isEmpty);
          await tester.tap(
            find
                .text(scale > 1.75 ? 'Folders' : 'Open local folders')
                .hitTestable(),
          );
          await tester.pumpAndSettle();
          expect(bridge.calls.single.$1, 'browse');
          expect(bridge.calls.single.$2, {'parent': 'mango-ui:root'});
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }
}
