import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show apple;
import 'cover_store_test.dart' show encoded, hash, other;
import 'remote_test.dart' show FakeBridge;

Json _track({
  bool valid = true,
  bool authorized = true,
  String? player,
  String name = 'Track',
}) {
  final d = apple(authorized: authorized, scope: player);
  d['state'].addAll({
    'artworkKey': valid ? hash : 'e' * 64,
    'title': name,
    'album': 'Album',
    'playing': true,
    'playbackState': 3,
    'outputRevision': 'd' * 32,
    'position': 1120,
  });
  d['state']['capabilities']['canPause'] = true;
  return d..['artworkBase64'] = encoded;
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> setup(
      WidgetTester t, {
      bool valid = true,
    }) async {
      final b = FakeBridge(), r = Remote(b);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 794);
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(t.view.reset);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(_track(valid: valid));
      await t.pumpAndSettle();
      expect(r.artworkIdentity != null, valid);
      expect(
        find.bySemanticsLabel('Enlarge album artwork'),
        valid ? findsOneWidget : findsNothing,
      );
      b.calls.clear();
      return (r, b);
    }

    testWidgets(
      '$platform artwork enlarges locally and closes without changing the player',
      (t) async {
        final (r, b) = await setup(t);
        await t.tap(find.bySemanticsLabel('Enlarge album artwork'));
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(
          find.bySemanticsLabel('Close artwork').hitTestable(),
          findsOneWidget,
        );
        final d = _track();
        d['state']['position'] = 2070;
        r.accept(d);
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(b.calls, isEmpty);
        t.view.physicalSize = const Size(490, 230);
        t.platformDispatcher.textScaleFactorTestValue = 2.6;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.tap(find.bySemanticsLabel('Close artwork'));
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final reason in [
      'player',
      'track',
      'approval',
      'background',
      'image',
    ]) {
      testWidgets('$platform enlarged art is retired on changed $reason', (
        t,
      ) async {
        final (r, b) = await setup(t);
        await t.tap(find.bySemanticsLabel('Enlarge album artwork'));
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        switch (reason) {
          case 'player':
            r.accept(_track(player: other));
          case 'track':
            r.accept(_track(name: 'New song'));
          case 'approval':
            r.accept(_track(authorized: false));
          case 'background':
            r.setForeground(false);
          case 'image':
            r.accept(_track(valid: false));
        }
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
        expect(find.bySemanticsLabel('Close artwork'), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }
    testWidgets(
      '$platform no enlargement of unverified or held previous artwork',
      (t) async {
        final (r, b) = await setup(t, valid: false);
        expect(find.bySemanticsLabel('Enlarge album artwork'), findsNothing);
        r.accept(_track());
        await t.pumpAndSettle();
        final hold = await t.startGesture(
          t.getCenter(find.bySemanticsLabel('Enlarge album artwork')),
        );
        r.accept(_track(name: 'New song'));
        await hold.up();
        await t.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
