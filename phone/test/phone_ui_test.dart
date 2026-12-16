import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:dx340_phone/playback_progress.dart';
import 'remote_test.dart' show FakeBridge, snapshot;
import '../test_support/volume_capture.dart' show VolumeCaptureBridge;

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform volume boundaries remain readable and guarded at large text',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          DX340App(remote: Remote(VolumeCaptureBridge(low: false))),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Volume up'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        if (platform == TargetPlatform.android) {
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Volume down'),
                )
                .onPressed,
            isNotNull,
          );
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Volume up'),
                )
                .onPressed,
            isNull,
          );
        } else {
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Volume down'),
                )
                .onPressed,
            isNotNull,
          );
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Volume up'),
                )
                .onPressed,
            isNull,
          );
        }
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform disables cached assisted rows without disabling native refresh',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final remote = Remote(FakeBridge());
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        remote.accept(
          snapshot(
            caps: {
              'canBrowse': true,
              'canPlayItem': true,
              'canBrowseFolders': false,
              'browseMode': 'direct',
              'uiBrowseReason': 'Enable Mango folder browsing on DX340.',
            },
            library: {
              'uiAssisted': true,
              'backId': 'old-back',
              'parent': 'old-scroll',
              'nextPage': 1,
              'items': [
                {
                  'id': 'old-file',
                  'title': 'Cached assisted file',
                  'playable': true,
                },
              ],
            },
          ),
        );
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        expect(
          find.text('Enable Mango folder browsing on DX340.'),
          findsOneWidget,
        );
        if (platform == TargetPlatform.android) {
          expect(
            tester
                .widget<ListTile>(
                  find.widgetWithText(ListTile, 'Cached assisted file'),
                )
                .enabled,
            false,
          );
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Show more'),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Browse source library'),
                )
                .onPressed,
            isNotNull,
          );
        } else {
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Cached assisted file'),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Show more'),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Browse source library'),
                )
                .onPressed,
            isNotNull,
          );
        }
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform can reach the last queue window and return to start',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        remote.accept(
          snapshot()..addAll({
            'queue': [
              {'id': '100', 'title': 'Last fixture track'},
            ],
            'queueRevision': 'q',
            'queuePage': {'offset': 100, 'total': 101, 'nextOffset': null},
          }),
        );
        await tester.tap(find.text('Queue').last);
        await tester.pumpAndSettle();
        expect(find.text('Queue items 101–101 of 101'), findsOneWidget);
        expect(find.text('Last fixture track'), findsOneWidget);
        expect(find.text('Next queue page'), findsNothing);
        await tester.tap(find.text('Start of queue'));
        await tester.pumpAndSettle();
        expect(bridge.calls.last.$2, {
          'type': 'GET_QUEUE',
          'args': {'offset': 0},
        });
        remote.accept(
          snapshot()..addAll({
            'queue': [
              {'id': '0', 'title': 'First fixture track'},
            ],
            'queueRevision': 'q2',
            'queuePage': {'offset': 0, 'total': 101, 'nextOffset': 1},
          }),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next queue page'));
        await tester.pumpAndSettle();
        expect(bridge.calls.last.$2, {
          'type': 'GET_QUEUE',
          'args': {'offset': 1, 'revision': 'q2'},
        });
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform explains source permission recovery with disabled transport',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        const reason =
            'On DX340, enable playback session access in Notification access settings, then refresh the player.';
        final remote = Remote(FakeBridge());
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        final data = snapshot(
          caps: {'canPlay': false, 'canBrowse': false, 'reason': reason},
        );
        data['state'] = {
          ...object(data['state']),
          'accessError': 'NOTIFICATION_ACCESS_REQUIRED',
        };
        remote.accept(data);
        await tester.pumpAndSettle();
        expect(find.text(reason), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Play'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        if (platform == TargetPlatform.android) {
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'Play'),
                )
                .onPressed,
            isNull,
          );
        } else {
          expect(
            tester
                .widget<CupertinoButton>(
                  find.widgetWithText(CupertinoButton, 'Play'),
                )
                .onPressed,
            isNull,
          );
        }
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        expect(find.text(reason), findsOneWidget);
        // Fresh capabilities after restoration reenable browsing; no command is replayed.
        remote.accept(snapshot(epoch: 'restored'));
        await tester.pumpAndSettle();
        expect(find.text(reason), findsNothing);
        expect(remote.can('canBrowse'), true);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform an unavailable library explains the version and returns to Player without a source command',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(375, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        const reason =
            'This Apple Music version hasn’t been verified for assisted browsing. Use Player for available controls.';
        const reset = 'Library changed. Browse again or refresh Queue.';
        final data = snapshot(
          source: 'com.apple.android.music',
          caps: {'canPlay': true, 'canBrowse': false, 'reason': reason},
        )..['status'] = reset;
        data['state'].addAll({'title': 'Paused track', 'playbackState': 2});
        remote.accept(data);
        await tester.pumpAndSettle();
        expect(find.text(reset), findsNothing);
        expect(find.text('Apple Music · Paused'), findsOneWidget);
        bridge.calls.clear();
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final scale in [1.0, 2.5]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pumpAndSettle();
          await tester.tap(find.text('Library').last);
          await tester.pumpAndSettle();
          expect(find.text('Apple Music library unavailable'), findsOneWidget);
          expect(find.text(reason), findsOneWidget);
          expect(find.text(reset), findsNothing);
          expect(find.text('Browse source library'), findsNothing);
          final back = find.text('Back to Player');
          await tester.scrollUntilVisible(
            back,
            160,
            scrollable: find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          );
          await tester.pumpAndSettle();
          expect(back.hitTestable(), findsOneWidget);
          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(find.text(reason), findsNothing);
          expect(bridge.calls, isEmpty);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform elapsed clock freezes on suspend and adds no BLE polling',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        var now = 0;
        final bridge = FakeBridge();
        final remote = Remote(
          bridge,
          progress: PlaybackProgress(nowMs: () => now),
        );
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        Json timing(String id, int position) {
          final data = snapshot(caps: {'canSeek': true});
          data['stateSampleId'] = id;
          data['stateAgeMs'] = 0;
          data['state'] = {
            ...object(data['state']),
            'position': position,
            'duration': 60000,
            'playing': true,
            'playbackState': 3,
            'playbackSpeed': 1,
          };
          return data;
        }

        remote.accept(timing('first', 10000));
        await tester.pump();
        await tester.scrollUntilVisible(
          find.byType(ElapsedTime),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        now += 2000;
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('0:12 / 1:00 · estimated'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Back 10 seconds'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        VoidCallback? seekAction() => platform == TargetPlatform.android
            ? tester
                  .widget<OutlinedButton>(
                    find.widgetWithText(OutlinedButton, 'Back 10 seconds'),
                  )
                  .onPressed
            : tester
                  .widget<CupertinoButton>(
                    find.widgetWithText(CupertinoButton, 'Back 10 seconds'),
                  )
                  .onPressed;
        final heldSeek = seekAction();
        expect(heldSeek, isNotNull);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        now += 30000;
        await tester.pump(const Duration(seconds: 30));
        expect(remote.progress.positionMs, 12000);
        expect(remote.progress.estimated, false);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(
          find.text('0:12 / 1:00 · refresh for current time'),
          findsOneWidget,
        );
        expect(bridge.calls.where((call) => call.$1 == 'resume').length, 1);
        expect(remote.progress.estimated, false);
        expect(
          seekAction(),
          isNull,
          reason: 'A frozen clock cannot supply a current seek target.',
        );
        heldSeek!();
        await tester.pump();
        expect(bridge.calls.where((call) => call.$1 == 'send'), isEmpty);
        remote.accept(timing('first', 40000));
        await tester.pump();
        expect(
          seekAction(),
          isNull,
          reason: 'A repeated old sample must not unlock seeking.',
        );
        remote.accept(timing('fresh', 45000));
        await tester.pump();
        now += 1000;
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('0:46 / 1:00 · estimated'), findsOneWidget);
        expect(bridge.calls.where((call) => call.$1 == 'send'), isEmpty);
        expect(seekAction(), isNotNull);
        await tester.tap(find.text('Back 10 seconds'));
        await tester.pump();
        expect(bridge.calls.where((call) => call.$1 == 'send').single.$2, {
          'type': 'SEEK',
          'args': {'position': 36000},
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform disconnected library has working Setup recovery at large text',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.pumpWidget(DX340App(remote: Remote(FakeBridge())));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        expect(find.text('Open Setup'), findsOneWidget);
        await tester.tap(find.text('Open Setup'));
        await tester.pumpAndSettle();
        expect(find.text('Connect'), findsOneWidget);
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.tap(find.text('Player').last);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Connect'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        if (platform == TargetPlatform.iOS) {
          expect(
            MediaQuery.textScalerOf(
              tester.element(find.text('Library').last),
            ).scale(10),
            10,
            reason:
                'Fixed-height iOS tabs follow Cupertino native sizing at accessibility text sizes.',
          );
          expect(
            MediaQuery.textScalerOf(
              tester.element(find.text('Connect your player')),
            ).scale(10),
            greaterThan(10),
            reason:
                'Reading content must still respect the user’s larger text setting.',
          );
        }
        // Player can start setup directly. Offline music controls stay absent.
        expect(find.text('Play'), findsNothing);
        expect(find.text('Pause'), findsNothing);
        expect(find.text('Connect').hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
