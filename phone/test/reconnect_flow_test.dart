import 'dart:async';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'connection_setup_test.dart' show ConnectionBridge, setupSnapshot;
import 'remote_test.dart' show FakeBridge, snapshot;

class SlowInitialState extends FakeBridge {
  final first = Completer<Json>();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) =>
      method == 'snapshot' ? first.future : super.call(method, args);
}

void main() {
  testWidgets('large iPhone connection titles fit whole words on all tabs', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final bridge = ConnectionBridge();
    final remote = Remote(bridge);
    await t.pumpWidget(DX340App(remote: remote));
    await t.pumpAndSettle();
    remote.accept(setupSnapshot('unsupported'));
    await t.pumpAndSettle();
    for (final tab in ['Player', 'Library', 'Queue', 'Setup']) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      final paragraph = t.renderObject<RenderParagraph>(
        find.text('Bluetooth unavailable'),
      );
      expect(
        paragraph.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 9),
        ),
        hasLength(1),
      );
      expect(find.text('Connection help'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await t.tap(find.text('Queue').last);
    await t.pumpAndSettle();
    final help = find.text('Connection help');
    await t.ensureVisible(help);
    await t.pumpAndSettle();
    await t.tap(help);
    await t.pumpAndSettle();
    expect(find.text('Hide connection help'), findsOneWidget);
    expect(bridge.calls, isNot(contains('connectPlayer')));
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  test('a late initial snapshot cannot replace live authorization', () async {
    final bridge = SlowInitialState();
    final remote = Remote(bridge);
    final start = remote.start();
    bridge.stream.add(setupSnapshot('connected'));
    bridge.first.complete(setupSnapshot('idle'));
    await start;
    expect(remote.connectionPhase, 'connected');
    expect(bridge.calls, isEmpty);
    remote.dispose();
  });

  test(
    'authorization during a permission request suppresses the second connect',
    () async {
      final bridge = ConnectionBridge()..permission = Completer<bool>();
      final remote = Remote(bridge)..accept(setupSnapshot('idle'));
      final connect = remote.connectPlayer(apple: false);
      remote.accept(setupSnapshot('connected'));
      bridge.permission!.complete(true);
      await connect;
      expect(bridge.calls, ['permissions']);
      expect(remote.authorized, isTrue);
      remote.dispose();
    },
  );

  test(
    'choosing a discovered device requires a current identity and is single use while dispatching',
    () async {
      final bridge = FakeBridge()..pending = Completer();
      final remote = Remote(bridge)
        ..accept(
          setupSnapshot('searching')
            ..['devices'] = [
              {'name': 'Player', 'id': 'correct'},
            ],
        );
      await remote.selectDiscovered('expired');
      final selection = remote.selectDiscovered('correct');
      await remote.selectDiscovered('correct');
      remote.accept(setupSnapshot('connecting'));
      bridge.pending!.complete();
      await selection;
      await remote.selectDiscovered('correct');
      expect(bridge.calls.single.$1, 'connect');
      expect(bridge.calls.single.$2['id'], 'correct');
      remote.dispose();
    },
  );

  test('only a deliberate visit to an empty native page may load it', () async {
    final bridge = FakeBridge()..pending = Completer();
    final remote = Remote(bridge);
    for (final mode in ['ui-assisted', 'direct']) {
      remote.accept(
        snapshot(
          caps: {'canBrowse': true, 'browseMode': mode, 'canReadQueue': true},
        ),
      );
      expect(bridge.calls, isEmpty);
      if (mode == 'ui-assisted') await remote.enterTab(1);
    }
    final root = remote.enterTab(1);
    await remote.enterTab(1);
    final queue = remote.enterTab(2);
    await remote.enterTab(2);
    bridge.pending!.complete();
    await Future.wait([root, queue]);
    expect(bridge.calls.map((call) => call.$1), ['browse', 'send']);
    expect(bridge.calls.last.$2['type'], 'GET_QUEUE');
    remote.accept(setupSnapshot('waiting'));
    remote.accept(setupSnapshot('connected'));
    expect(bridge.calls, hasLength(2));
    remote.dispose();
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<void> launch(WidgetTester tester, Remote remote) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(DX340App(remote: remote));
      await tester.pumpAndSettle();
    }

    testWidgets(
      '$platform Cancel stays under a finger through the saved connection cycle on every tab',
      (tester) async {
        final bridge = ConnectionBridge();
        final remote = Remote(bridge);
        await launch(tester, remote);
        const player = 'My long portable music player name in the other room';
        for (final tab in ['Player', 'Library', 'Queue', 'Setup']) {
          remote.accept(setupSnapshot('idle'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          bridge.calls.clear();
          Future<void> phase(String name) async {
            remote.accept(
              setupSnapshot(name)
                ..['connectionSetup']['savedName'] = player
                ..['connectionSetup']['resumeOnOpen'] = true
                ..['status'] =
                    'Keep Remote open. Bluetooth can take a few moments to find your saved player. If Companion stopped, reopen it once.',
            );
            await tester.pump(const Duration(milliseconds: 60));
          }

          await phase('connecting');
          final cancel = find.text('Cancel connection');
          await tester.ensureVisible(cancel);
          await tester.pump();
          final center = tester.getCenter(cancel);
          final press = await tester.startGesture(center);
          for (final step in ['retrying', 'waiting', 'connecting']) {
            await phase(step);
            expect(tester.getCenter(cancel), center, reason: '$tab / $step');
          }
          await press.up();
          await tester.pump(const Duration(milliseconds: 350));
          expect(bridge.calls, ['disconnect'], reason: tab);
          expect(remote.connectionPhase, 'idle');
          expect(remote.resumeOnOpen, isFalse);
        }
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform releasing a stale Cancel cannot disconnect a newly approved link',
      (tester) async {
        final bridge = ConnectionBridge();
        final remote = Remote(bridge);
        await launch(tester, remote);
        remote.accept(setupSnapshot('waiting'));
        await tester.pump();
        bridge.calls.clear();
        final press = await tester.startGesture(
          tester.getCenter(find.text('Cancel connection')),
        );
        remote.accept(setupSnapshot('connected'));
        // Release before Flutter replaces the old button on the next frame.
        await press.up();
        await tester.pumpAndSettle();
        expect(bridge.calls, isEmpty);
        expect(remote.authorized, isTrue);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform Disconnect cannot land on a replacement link between frames',
      (tester) async {
        final bridge = ConnectionBridge();
        final remote = Remote(bridge);
        await launch(tester, remote);
        remote.accept(setupSnapshot('connected'));
        await tester.tap(find.text('Setup').last);
        await tester.pumpAndSettle();
        bridge.calls.clear();
        final press = await tester.startGesture(
          tester.getCenter(find.text('Disconnect')),
        );
        remote.accept(setupSnapshot('retrying'));
        remote.accept(setupSnapshot('connected'));
        await press.up();
        await tester.pumpAndSettle();
        expect(bridge.calls, isEmpty);
        expect(remote.authorized, isTrue);
        await tester.tap(find.text('Disconnect'));
        await tester.pumpAndSettle();
        expect(bridge.calls, ['disconnect']);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform waiting hides stale controls and Cancel stops the connection once',
      (tester) async {
        final bridge = ConnectionBridge();
        final remote = Remote(bridge);
        await launch(tester, remote);
        remote.accept(
          setupSnapshot('waiting')..['status'] = 'Listening for your player.',
        );
        await tester.pump();
        expect(find.text('Waiting for DX340'), findsOneWidget);
        expect(find.text('Play'), findsNothing);
        expect(find.text('Connect to DX340'), findsNothing);
        await tester.tap(find.text('Cancel connection'));
        await tester.pumpAndSettle();
        expect(
          bridge.calls.where((name) => name == 'disconnect'),
          hasLength(1),
        );
        expect(bridge.calls, isNot(contains('send')));
        expect(find.text('Connect to DX340'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform saved player reconnects from any destination without visiting Setup',
      (tester) async {
        final bridge = ConnectionBridge();
        final remote = Remote(bridge);
        await launch(tester, remote);
        remote.accept(setupSnapshot('idle'));
        await tester.pump();
        for (final tab in ['Player', 'Library', 'Queue']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Connect to DX340'));
          await tester.pumpAndSettle();
        }
        expect(
          bridge.calls.where((name) => name == 'connectPlayer'),
          hasLength(3),
        );
        expect(bridge.calls, isNot(contains('send')));
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final tab in ['Library', 'Queue']) {
      testWidgets(
        '$platform $tab handles player choice and approval in place',
        (tester) async {
          final bridge = ConnectionBridge();
          final remote = Remote(bridge);
          await launch(tester, remote);
          remote.accept(setupSnapshot('idle'));
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          bridge.calls.clear();
          await tester.tap(find.text('Connect to DX340'));
          await tester.pump();
          final choices = setupSnapshot('choosing')
            ..['devices'] = [
              {'id': 'player-abc123', 'name': 'Player'},
              {'id': 'player-def456', 'name': 'Player'},
            ];
          remote.accept(choices);
          await tester.pumpAndSettle();
          expect(find.text('Open Setup'), findsNothing);
          expect(
            find.text('Connect to Player · def456').hitTestable(),
            findsOneWidget,
          );
          await tester.tap(find.text('Connect to Player · abc123'));
          await tester.pump();
          remote.accept(setupSnapshot('approval'));
          await tester.pump();
          expect(
            find.text('Approve this phone on your player'),
            findsOneWidget,
          );
          remote.accept(setupSnapshot('connected'));
          await tester.pumpAndSettle();
          expect(find.text(tab), findsNWidgets(2));
          expect(bridge.calls, ['permissions', 'connectPlayer', 'connect']);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets(
      '$platform unavailable hardware offers no broken Connect or Scan actions',
      (tester) async {
        final remote = Remote(ConnectionBridge());
        await launch(tester, remote);
        remote.accept(setupSnapshot('unsupported'));
        for (final tab in ['Player', 'Library', 'Queue', 'Setup']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          expect(find.text('Bluetooth unavailable'), findsOneWidget);
          expect(find.text('Connect to DX340'), findsNothing);
          expect(find.text('Choose another player'), findsNothing);
          expect(find.text('Turn on Bluetooth'), findsNothing);
        }
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
