import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

Json page({
  String source = Remote.mango,
  bool pending = false,
  bool authorized = true,
  bool browse = true,
  Json? library,
}) {
  final mango = <String, dynamic>{
    'canBrowseMusicFolder': true,
    'canPlayMusicFile': true,
    'canBrowse': browse,
    'canPlayItem': true,
    'browseMode': 'direct',
  };
  final apple = <String, dynamic>{
    'canBrowse': browse,
    'canPlayItem': true,
    'canWakeForLibrary': true,
    'browseMode': 'ui-assisted',
  };
  return snapshot(
      source: source,
      epoch: 'live-$source',
      authorized: authorized,
      mutation: pending,
      caps: source == Remote.mango ? mango : apple,
      library: library,
    )
    ..['sources'] = [
      {'id': Remote.mango, 'installed': true, 'capabilities': mango},
      {'id': Remote.appleMusic, 'installed': true, 'capabilities': apple},
    ];
}

void main() {
  test(
    'one explicit switch waits for confirmation and cannot replay',
    () async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)
        ..accept(page())
        ..restoreTab(1);
      await remote.openLibrary(Remote.appleMusic);
      await remote.openLibrary(Remote.appleMusic);
      expect(bridge.calls.single.$2['type'], 'SELECT_SOURCE');
      remote.accept(page(source: Remote.appleMusic, pending: true));
      expect(bridge.calls.length, 1);
      remote.accept(page(source: Remote.appleMusic));
      remote.accept(page(source: Remote.appleMusic));
      expect(bridge.calls.map((c) => c.$1), ['send', 'browse']);
      remote.dispose();
    },
  );
  for (final cause in ['left', 'background', 'link', 'unavailable', 'timer']) {
    testWidgets('drops pending Apple navigation on $cause', (tester) async {
      final bridge = FakeBridge();
      final remote = Remote(bridge)
        ..accept(page())
        ..restoreTab(1);
      await remote.openLibrary(Remote.appleMusic);
      switch (cause) {
        case 'left':
          await remote.enterTab(0);
        case 'background':
          remote.setForeground(false);
        case 'link':
          remote.accept(page(authorized: false));
        case 'unavailable':
          remote.accept(page(source: Remote.appleMusic, browse: false));
        case 'timer':
          await tester.pump(const Duration(seconds: 10));
      }
      remote.accept(page(source: Remote.appleMusic));
      expect(bridge.calls.length, 1);
      expect(remote.busy, isFalse);
      remote.dispose();
    });
  }
  test(
    'Music page returns to the correct parent page and cannot play when access is lost',
    () async {
      final bridge = FakeBridge();
      final row = {'id': 'music:folder:x', 'title': 'Band', 'browsable': true};
      final remote = Remote(bridge)
        ..accept(
          page(
            library: {
              'musicFolder': true,
              'revision': 'r',
              'page': 2,
              'requestedParent': 'music:folder:prior',
              'items': [row],
            },
          ),
        );
      await remote.open(row, revision: 'r', sourceScope: remote.scope);
      final file = {
        'id': 'mango-ui:music:x',
        'title': 'Song.flac',
        'playable': true,
      };
      final selected = page(
        library: {
          'musicFolder': true,
          'revision': 'r',
          'items': [file],
        },
      );
      (selected['state']['capabilities'] as Json)['canPlayMusicFile'] = false;
      remote.accept(selected);
      await remote.playItem(file, revision: 'r', sourceScope: remote.scope);
      await remote.back();
      expect(bridge.calls.length, 2);
      expect(bridge.calls.last.$1, 'browse');
      expect(bridge.calls.last.$2, {'parent': 'music:folder:prior', 'page': 2});
      remote.dispose();
    },
  );
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform Music keeps a full two-line failure above the same file',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(360, 732);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        remote.accept(page());
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        Json files(String message) => page(
          library: {
            'title': 'My album',
            'musicFolder': true,
            'revision': 'r',
            'items': [
              for (var i = 1; i < 10; i++)
                {
                  'id': 'mango-ui:music:$i',
                  'title': 'Song $i.flac',
                  'playable': true,
                },
            ],
          },
        )..['status'] = message;
        remote.accept(files('Library loaded.'));
        await tester.pumpAndSettle();
        final song = find.text('Song 1.flac');
        final initial = tester.getRect(song);
        bridge.calls.clear();
        const error = 'Browse again. Check player for prompts.';
        for (final message in [
          error,
          'Check the player.\nThen open Music again.',
        ]) {
          remote.accept(files(message));
          await tester.pumpAndSettle();
          final text = find.text(message);
          expect(text, findsOneWidget);
          final scroll = tester.state<ScrollableState>(
            find.ancestor(of: text, matching: find.byType(Scrollable)).first,
          );
          expect(
            scroll.position.maxScrollExtent,
            0,
            reason: 'The whole recovery instruction should be visible at once.',
          );
          expect(tester.getRect(song), initial);
          expect(song.hitTestable(), findsOneWidget);
        }
        expect(bridge.calls, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final scale in [1.0, 2.5]) {
      testWidgets('$platform library switch at $scale text scale', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(360, 670);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        remote.accept(page());
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        expect(bridge.calls.last.$1, 'browse');
        final selector = find.bySemanticsLabel('Apple Music');
        expect(selector, findsOneWidget);
        await tester.tap(selector);
        await tester.pump();
        expect(bridge.calls.last.$2['type'], 'SELECT_SOURCE');
        remote.accept(page(source: Remote.appleMusic, browse: false));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Music'));
        await tester.pump();
        expect(bridge.calls.last.$2['args'], {'source': Remote.mango});
        remote.accept(page());
        await tester.pumpAndSettle();
        expect(bridge.calls.last.$1, 'browse');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
