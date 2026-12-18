import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'continuous_library_test.dart' show assisted, local;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

Json first() => frame(count: 2, end: false);
Json more() =>
    assisted('b', 1, [2, 3], folders: true, end: true, from: 'ui:a:scroll')
      ..['title'] = 'Playlists'
      ..['appleLayout'] = 'playlists'
      ..['appleSection'] = 'Playlists';

Future<Remote> reading(FakeBridge b) async {
  final r = Remote(b)..accept(apple(frame: first()));
  await r.enterTab(1);
  r.userScrolled(1);
  return r;
}

void main() {
  test('Back waits for a fresh parent control and uses it only once', () async {
    final b = FakeBridge();
    final r = await reading(b);
    addTearDown(r.dispose);
    final read = r.extendLibrary();
    final back = r.back();
    await r.back();
    await r.openSection('Albums');
    expect(r.busy, isTrue);
    expect(b.calls, hasLength(1));
    r.accept(apple(frame: more()));
    await read;
    await back;
    expect(b.calls, hasLength(2));
    expect(b.calls.last.$1, 'browse');
    expect(b.calls.last.$2['parent'], 'ui:b:back');
    expect(r.openingDestination, isNull);
  });

  test(
    'switching to Music during a page read waits for player confirmation',
    () async {
      final b = FakeBridge();
      final r = await reading(b);
      addTearDown(r.dispose);
      final read = r.extendLibrary();
      final change = r.openLibrary(Remote.mango);
      await r.openSection('Albums');
      expect(b.calls, hasLength(1));
      r.accept(apple(frame: more()));
      await read;
      await change;
      expect(b.calls, hasLength(2));
      expect(b.calls.last, ('send', b.calls.last.$2));
      expect(b.calls.last.$2, {
        'type': 'SELECT_SOURCE',
        'args': {'source': Remote.mango},
      });
      expect(r.busy, isTrue);
      r.accept(page()..['connectionSetup'] = r.connectionSetup);
      expect(b.calls.last, ('browse', b.calls.last.$2));
      expect(b.calls.last.$2, isEmpty);
      expect(b.calls, hasLength(3));
      r.accept(
        page(library: local(0))..['connectionSetup'] = r.connectionSetup,
      );
      expect(b.calls, hasLength(3));
    },
  );

  for (final cause in [
    'tab',
    'background',
    'disconnect',
    'epoch',
    'new player',
    'mutation',
    'rejected',
    'timeout',
    'lost capability',
    'dispose',
  ]) {
    testWidgets('no deferred source change across $cause', (tester) async {
      final b = FakeBridge();
      final r = await reading(b);
      final read = r.extendLibrary();
      final change = r.openLibrary(Remote.mango);
      expect(r.openingDestination, 'Music');
      final next = apple(frame: more());
      switch (cause) {
        case 'tab':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'disconnect':
          r.accept(apple(authorized: false));
        case 'epoch':
          next['state']['sourceEpoch'] = 'new';
        case 'new player':
          next['connectionSetup']['coverScope'] = 'd' * 32;
        case 'mutation':
          r.accept(apple(frame: {'loading': true})..['mutationPending'] = true);
        case 'rejected':
          next['library']['collectionId'] = 'wrong';
        case 'timeout':
          await tester.pump(const Duration(seconds: 14));
        case 'lost capability':
          next['state']['capabilities']['canBrowse'] = false;
        case 'dispose':
          r.dispose();
      }
      r.accept(next);
      await read;
      await change;
      expect(b.calls, hasLength(1));
      expect(b.calls.single.$1, 'browse');
      expect(r.openingDestination, isNull);
      if (cause != 'dispose') r.dispose();
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform Albums accepts a tap on a short list while more rows load',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(412, 860);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple());
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        r.accept(apple(frame: first()));
        await t.pump();
        await t.pump(const Duration(milliseconds: 80));
        expect(r.appending, isTrue);
        r.accept(apple(frame: {'loading': true}));
        await t.pump();
        final row = find.text('Track 0').first;
        final bounds = t.getRect(row);
        final start = b.calls.length;
        await t.tap(find.text('Albums').first);
        await t.pump();
        expect(find.text('Opening Albums…'), findsOneWidget);
        expect(t.getRect(row), bounds);
        await t.tap(find.text('Albums').first);
        await t.tap(row);
        await t.pump();
        expect(b.calls, hasLength(start));
        r.accept(apple(frame: more()));
        await t.pump();
        await t.pump(const Duration(milliseconds: 60));
        expect(b.calls, hasLength(start + 1));
        expect(b.calls.last.$1, 'browse');
        expect(b.calls.last.$2['section'], 'Albums');
        r.accept(
          apple(
            frame: frame(section: 'Albums', revision: 'third'),
          ),
        );
        await t.pumpAndSettle();
        expect(b.calls, hasLength(start + 1));
        expect(r.appleSection, 'Albums');
        expect(find.text('Opening Albums…'), findsNothing);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
