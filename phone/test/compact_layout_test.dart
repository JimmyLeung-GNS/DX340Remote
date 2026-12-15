import 'dart:ui' show SemanticsAction;
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_test.dart' show FakeBridge, snapshot;

Json music({bool pending = false, bool locked = false, bool playing = true}) {
  final data = snapshot(
    mutation: pending,
    caps: {
      'canBrowse': true,
      'canBrowseFolders': !locked,
      'uiBrowseReason': locked
          ? 'This player locked during browsing. Wake it and open the app before selecting music.'
          : '',
      'canPlayItem': true,
      'canReadQueue': true,
      'canPlay': true,
      'canPause': true,
    },
    library: {
      'revision': 'mango-page',
      'uiAssisted': true,
      'items': [
        {
          'id': 'sub',
          'title': 'A large album folder with a long name',
          'browsable': true,
        },
        for (var i = 1; i <= 8; i++)
          {'id': 'song-$i', 'title': 'Track $i', 'playable': true},
      ],
    },
  );
  data['state'].addAll({
    'title': 'Test song',
    'artist': 'Fixture',
    'playing': playing,
  });
  data['sources'] = [
    {'id': 'mango', 'name': 'Mango Player'},
  ];
  data['status'] = pending
      ? 'Waiting for playback confirmation, which may take several seconds.'
      : 'Connected to player';
  data['queue'] = [
    {'id': 'q1', 'title': 'Song 1'},
  ];
  data['queuePage'] = {'offset': 0, 'total': 1};
  return data;
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> launch(
      WidgetTester tester,
      Size size,
      double scale,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final bridge = FakeBridge();
      final remote = Remote(bridge);
      await tester.pumpWidget(DX340App(remote: remote));
      await tester.pumpAndSettle();
      remote.accept(music());
      await tester.pumpAndSettle();
      return (remote, bridge);
    }

    testWidgets('$platform large text keeps one distinct Play or Pause target', (
      tester,
    ) async {
      final (remote, bridge) = await launch(tester, const Size(320, 640), 3.2);
      for (final allowed in [false, true]) {
        for (final playing in [true, false]) {
          final state = music(playing: playing);
          state['state']['capabilities'][playing ? 'canPause' : 'canPlay'] =
              allowed;
          remote.accept(state);
          await tester.pumpAndSettle();
          final label = playing ? 'Pause' : 'Play';
          final glyph = find.byIcon(playing ? Icons.pause : Icons.play_arrow);
          await tester.scrollUntilVisible(
            glyph,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(
            find.text(label),
            findsNothing,
            reason:
                'Use an accessible icon instead of wrapping a word between skip buttons.',
          );
          final control = find.bySemanticsLabel(label);
          expect(control, findsOneWidget);
          expect(
            tester.getSize(control).shortestSide,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester
                .getSemantics(control)
                .getSemanticsData()
                .hasAction(SemanticsAction.tap),
            allowed,
          );
          expect(tester.takeException(), isNull);
        }
      }
      expect(bridge.calls.where((call) => call.$1 == 'send'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    for (final (size, scale) in [
      (const Size(640, 320), 1.0),
      (const Size(568, 280), 3.2),
      (const Size(320, 568), 3.2),
    ]) {
      testWidgets(
        '$platform $size scale $scale keeps Library and Queue reachable',
        (tester) async {
          final (remote, bridge) = await launch(tester, size, scale);
          for (final tab in ['Library', 'Queue']) {
            await tester.tap(find.text(tab).last);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final list = find.byType(ListView);
            expect(tester.getSize(list).height, greaterThanOrEqualTo(60));
            final pause = find.byIcon(Icons.pause);
            expect(pause.hitTestable(), findsOneWidget);
            if (tab == 'Library') {
              expect(
                find.byIcon(Icons.library_music).hitTestable(),
                findsOneWidget,
              );
            }
            final original = tester.getTopLeft(list);
            remote.accept(music(pending: true));
            await tester.pump();
            expect(tester.getTopLeft(list), original);
            remote.accept(music());
            await tester.pumpAndSettle();
            final row = find.text(tab == 'Library' ? 'Track 1' : 'Song 1');
            await tester.scrollUntilVisible(
              row,
              tester.getSize(list).height * 0.65,
              continuous: true,
              scrollable: find.descendant(
                of: list,
                matching: find.byType(Scrollable),
              ),
            );
            await tester.pumpAndSettle();
            expect(row.hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(pause);
            await tester.pumpAndSettle();
          }
          expect(
            bridge.calls.where(
              (call) => call.$1 == 'send' && call.$2['type'] == 'SET_PLAYING',
            ),
            hasLength(2),
          );
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets(
      '$platform pending status and device lock cannot shift a row under a tap',
      (tester) async {
        final (remote, bridge) = await launch(tester, const Size(374, 852), 1);
        final play = find.byIcon(Icons.pause);
        final before = tester.getCenter(play);
        remote.accept(music(pending: true));
        await tester.pump();
        expect(tester.getCenter(play), before);
        remote.accept(music());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        final folder = find.text('A large album folder with a long name');
        final folderWidth = tester.getSize(folder).width;
        final row = find.text('Track 1');
        final initial = tester.getTopLeft(row);
        final finger = await tester.startGesture(tester.getCenter(row));
        for (final change in [music(pending: true), music(locked: true)]) {
          remote.accept(change);
          await tester.pump();
          expect(tester.getSize(folder).width, folderWidth);
          expect(tester.getTopLeft(row), initial);
        }
        await finger.up();
        await tester.pumpAndSettle();
        expect(bridge.calls.where((call) => call.$1 == 'send'), isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
