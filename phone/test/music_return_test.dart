import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'continuous_library_test.dart' show directory;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

const parent = 'music:folder:1';
const player = '0123456789abcdef0123456789abcdef';

Json live(
  Json frame, {
  String phase = 'connected',
  String identity = player,
  bool resume = true,
  bool saved = true,
  bool pending = false,
}) =>
    page(library: frame, authorized: phase == 'connected', pending: pending)
      ..['connectionSetup'] = {
        'phase': phase,
        'resumeOnOpen': resume,
        'hasSavedPlayer': saved,
        if (phase == 'connected') 'coverScope': identity,
      };

Json folder(int number) => directory(parent: parent, number: number, count: 62);

Future<void> openAlbum(Remote r) async {
  r.accept(live(directory(folders: true)));
  await r.enterTab(1);
  await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
  r.accept(live(folder(0)));
  final more = r.extendLibrary();
  r.accept(live({'loading': true}));
  r.accept(live(folder(1)));
  await more;
  expect(r.canGoBack, isTrue);
  expect(r.libraryRows, hasLength(50));
  expect(r.canSearchFolder, isTrue);
}

void main() {
  test(
    'Saved Music returns earlier rows and Back without resuming an action',
    () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      await openAlbum(r);
      final gesture = r.listIdentity!;
      final folderAction = r.musicFolderLocation!;
      final row = r.libraryRows.first;
      b.calls.clear();
      r.setForeground(false);
      for (final phase in ['retrying', 'connecting', 'waiting']) {
        r.accept(live(folder(1), phase: phase));
        expect(r.waitingForFolder, isTrue);
        expect(r.libraryRows, hasLength(50));
        expect(r.waitingForMore, isTrue);
        expect(r.canExtendLibrary, isFalse);
        expect(r.musicFolderLocation, isNull);
        expect(r.listIdentity, isNull);
        expect(r.canGoBack, isFalse);
        expect(r.canSearchFolder, isFalse);
      }
      r.accept(live(folder(1)));
      r.setForeground(true);
      expect(r.waitingForFolder, isFalse);
      expect(r.libraryRows, hasLength(50));
      expect(r.canGoBack, isTrue);
      expect(r.canSearchFolder, isTrue);
      expect(r.canExtendLibrary, isFalse);
      await r.activateRow(gesture, 0, row);
      await r.reloadMusicFolder(folderAction);
      await r.extendLibrary();
      expect(b.calls, isEmpty);
      r.userScrolled(1);
      final more = r.extendLibrary();
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2, {'parent': parent, 'page': 2});
      r.accept(live(folder(2)));
      await more;
      expect(r.libraryRows.map((v) => v['title']), [
        for (var i = 0; i < 62; i++) '$i.flac',
      ]);
      expect(r.libraryInvalidated, isFalse);
      await r.back();
      expect(b.calls.last.$2, {'parent': null});
    },
  );

  test('A background timeout keeps the folder for automatic resume', () async {
    final b = FakeBridge();
    final r = Remote(b);
    addTearDown(r.dispose);
    await openAlbum(r);
    final old = r.listIdentity!;
    final oldAction = r.musicFolderLocation!;
    final position = r.listScrollLocation;
    final row = r.libraryRows.first;
    b.calls.clear();
    r.setForeground(false);
    for (final phase in [
      'retrying',
      'waiting',
      'connecting',
      'failed',
      'failed',
    ]) {
      r.accept(live(folder(1), phase: phase));
    }
    expect(r.waitingForFolder, isFalse);
    expect(r.connectionInProgress, isFalse);
    expect(r.listIdentity, isNull);
    expect(r.canGoBack, isFalse);
    r.setForeground(true);
    expect(r.connectionPhase, 'failed');
    expect(r.canSearchFolder, isFalse);
    r.accept(live(folder(1), phase: 'connecting'));
    expect(r.waitingForFolder, isTrue);
    expect(r.listScrollLocation, same(position));
    r.accept(live(folder(1)));
    expect(r.libraryRows, hasLength(50));
    expect(r.canSearchFolder, isTrue);
    expect(r.canGoBack, isTrue);
    expect(r.listIdentity, isNot(same(old)));
    expect(r.musicFolderLocation, isNot(same(oldAction)));
    await r.activateRow(old, 0, row);
    await r.reloadMusicFolder(oldAction);
    await r.extendLibrary();
    expect(b.calls, isEmpty);
  });

  for (final event in [
    'manual connect',
    'foreground failure',
    'controller change',
    'grant change',
    'missing page',
    'unavailable Bluetooth',
    'changed row',
    'left Library',
  ]) {
    test('A background timeout cannot carry a folder through $event', () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      await openAlbum(r);
      final prior = r.listScrollLocation;
      r.setForeground(false);
      r.accept(live(folder(1), phase: 'waiting'));
      r.accept(live(folder(1), phase: 'failed'));
      b.calls.clear();
      switch (event) {
        case 'manual connect':
          r.setForeground(true);
          await r.connectPlayer(apple: false);
          expect(b.calls.single.$1, 'permissions');
          b.calls.clear();
        case 'foreground failure':
          r.setForeground(true);
          r.accept(live(folder(1), phase: 'connecting'));
          r.accept(live(folder(1), phase: 'failed'));
        case 'controller change':
          r.accept(live(folder(1), identity: '1' * 32));
        case 'grant change':
          final data = live(folder(1), phase: 'failed');
          data['state']['sourceEpoch'] = 'replaced';
          r.accept(data);
        case 'missing page':
          r.accept(live({}, phase: 'failed'));
        case 'unavailable Bluetooth':
          r.accept(live(folder(1), phase: 'bluetoothOff'));
        case 'changed row':
          final listing = folder(1);
          listing['items'][0]['title'] = 'Replaced';
          r.accept(live(listing, phase: 'failed'));
        case 'left Library':
          r.restoreTab(0);
          r.restoreTab(1);
      }
      r.setForeground(true);
      r.accept(live(folder(1), phase: 'connecting'));
      r.accept(live(folder(1)));
      expect(r.listScrollLocation, isNot(same(prior)));
      expect(r.libraryRows, hasLength(25));
      expect(r.partialMusicFolder, isTrue);
      expect(r.canGoBack, isFalse);
      expect(b.calls, isEmpty);
    });
  }

  test(
    'A repeated loss still permits one fresh tap on an earlier file',
    () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      await openAlbum(r);
      r.startFolderSearch(r.musicFolderLocation!);
      final location = r.musicFolderLocation!;
      r.editFolderSearch(location, 'a private name');
      b.calls.clear();
      for (var i = 0; i < 2; i++) {
        r.accept(live(folder(1), phase: 'retrying'));
        if (i == 0) r.setForeground(false);
        final returned = live(folder(1));
        returned['state']['outputRevision'] = '$i' * 32;
        r.accept(returned);
        r.setForeground(true);
        expect(r.canSearchFolder, isTrue);
        expect(r.searchingFolder, isFalse);
        expect(r.folderQuery, isEmpty);
        expect(r.canGoBack, isTrue);
        expect(r.canExtendLibrary, isFalse);
      }
      r.startFolderSearch(location);
      expect(r.searchingFolder, isFalse);
      expect(b.calls, isEmpty);
      await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      expect(b.calls.single.$2, {
        'type': 'PLAY_ITEM',
        'args': {
          'item': 'mango-ui:music:0',
          'outputRevision': '1' * 32,
          'revision': 'live-${Remote.mango}',
        },
      });
    },
  );

  test(
    'The 10,000th file survives repeated returns across 400 pages',
    () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      Json songs(int page) =>
          directory(number: page, parent: parent, count: 10000);
      r.accept(live(directory(folders: true)));
      await r.enterTab(1);
      await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      r.accept(live(songs(0)));
      b.calls.clear();
      final scroll = r.listScrollLocation;
      for (var i = 1; i <= 399; i++) {
        r.userScrolled(1);
        final read = r.extendLibrary();
        expect(b.calls.single.$2, {'parent': parent, 'page': i});
        r.accept(live({'loading': true}));
        r.accept(live(songs(i)));
        await read;
        b.calls.clear();
        if (i % 9 != 0 && i != 399) continue;
        final old = r.listIdentity!;
        final first = r.libraryRows.first;
        r.accept(live(songs(i), phase: 'retrying'));
        expect(r.listScrollLocation, same(scroll));
        expect(r.libraryRows, hasLength(25 * (i + 1)));
        r.accept(live(songs(i)));
        await r.activateRow(old, 0, first);
        expect(b.calls, isEmpty);
        expect(r.canSearchFolder, isTrue);
        expect(r.canGoBack, isTrue);
      }
      expect(r.listHasMore, isFalse);
      expect(r.libraryRows.map((row) => row['title']), [
        for (var i = 0; i < 10000; i++) '$i.flac',
      ]);
      await r.activateRow(r.listIdentity!, 9999, r.libraryRows.last);
      expect(b.calls.single.$2['type'], 'PLAY_ITEM');
      expect(b.calls.single.$2['args']['item'], 'mango-ui:music:9999');
    },
  );

  for (final boundary in [
    'manual',
    'left',
    'failed',
    'approval',
    'moved',
    'bluetoothOff',
    'permission',
    'busy',
    'idle',
    'searching',
    'changed player',
    'no identity',
    'resume off',
    'no saved player',
    'storage',
    'mode',
    'grant',
    'browse',
    'source',
    'app',
    'missing',
    'expired',
    'epoch',
    'revision',
    'scope',
    'title',
    'order',
    'id',
    'folder',
    'collection',
    'total',
    'page',
    'next',
    'assisted',
    'loading',
    'playlist',
    'pending',
    'gap before approval',
  ]) {
    test('No Music history or queued input crosses $boundary', () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      await openAlbum(r);
      final savedGesture = r.listIdentity!;
      final savedLocation = r.musicFolderLocation!;
      final first = r.libraryRows.first;
      b.calls.clear();
      r.accept(live(folder(1), phase: 'retrying'));
      final page = folder(1);
      final returned = live(page);
      final link = returned['connectionSetup'];
      final state = returned['state'];
      final caps = state['capabilities'];
      switch (boundary) {
        case 'manual':
          await r.cancelConnection();
          expect(b.calls.single.$1, 'disconnect');
          b.calls.clear();
        case 'left':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'changed player':
          link['coverScope'] = '1' * 32;
        case 'no identity':
          link.remove('coverScope');
        case 'resume off':
          link['resumeOnOpen'] = false;
        case 'no saved player':
          link['hasSavedPlayer'] = false;
        case 'storage':
          state['sourceEpoch'] = 'new epoch';
        case 'mode':
          caps['browseMode'] = 'ui-assisted';
        case 'grant':
          caps['canBrowseMusicFolder'] = false;
        case 'browse':
          caps['canBrowse'] = false;
        case 'source':
          state['source'] = Remote.appleMusic;
        case 'app':
          returned['sources'].first['installed'] = false;
        case 'missing':
          returned['library'] = {};
        case 'expired':
          page['invalidated'] = true;
        case 'epoch':
          page['scopeEpoch'] = 'old';
        case 'revision':
          page['revision'] = 'new';
        case 'scope':
          page['scopeSource'] = Remote.appleMusic;
        case 'title':
          page['items'].last['title'] = 'Different';
        case 'order':
          page['items'] = page['items'].reversed.toList();
        case 'id':
          page['items'].last['id'] = 'replaced';
        case 'folder':
          page['parent'] = 'music:folder:2';
        case 'collection':
          page['collectionId'] = 'another';
        case 'total':
          page['total'] = 68;
        case 'page':
          page['page'] = 3;
        case 'next':
          page['nextPage'] = null;
        case 'assisted':
          page['uiAssisted'] = true;
        case 'loading':
          page['loading'] = true;
        case 'playlist':
          page['playlistCheckRevision'] = 'unexpected';
        case 'pending':
          returned['mutationPending'] = true;
        case 'gap before approval':
          r.accept(live({}, phase: 'waiting'));
        default:
          r.accept(live(folder(1), phase: boundary));
      }
      r.accept(returned);
      expect(r.canGoBack, isFalse);
      expect(r.libraryRows.length, lessThanOrEqualTo(25));
      expect(r.listIdentity, isNot(same(savedGesture)));
      r.accept(live(folder(1)));
      await r.reloadMusicFolder(savedLocation);
      await r.activateRow(savedGesture, 0, first);
      expect(r.libraryRows, hasLength(25));
      expect(r.fromBeginning, isFalse);
      expect(r.canGoBack, isFalse);
      expect(b.calls, isEmpty);
    });
  }

  test(
    'An interrupted page and a held selection never resume on return',
    () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      await openAlbum(r);
      b.calls.clear();
      final more = r.extendLibrary();
      final tap = r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      r.accept(live({'loading': true}));
      r.accept(live({}, phase: 'retrying'));
      r.accept(live({}));
      await more;
      await tap;
      expect(r.libraryRows, isEmpty);
      expect(r.canGoBack, isFalse);
      expect(b.calls.single.$1, 'browse');
      await r.enterTab(1);
      expect(b.calls.last.$2, isEmpty);
      expect(b.calls, hasLength(2));
    },
  );

  test(
    'A stored Music page alone cannot continue as if it began at zero',
    () async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(live(folder(1)))
        ..restoreTab(1);
      addTearDown(r.dispose);
      expect(r.canSearchFolder, isFalse);
      expect(r.canGoBack, isFalse);
      expect(r.libraryRows, hasLength(25));
      r.userScrolled(1);
      expect(r.canExtendLibrary, isFalse);
      expect(r.listHasMore, isFalse);
      final partial = r.musicFolderLocation!;
      await r.reloadMusicFolder(partial);
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2, {'parent': parent});
      r.accept(live(folder(0)));
      expect(r.libraryRows.first['title'], '0.flac');
      expect(r.canSearchFolder, isTrue);
      expect(r.canExtendLibrary, isTrue);
      await r.reloadMusicFolder(partial);
      expect(b.calls, hasLength(1));
    },
  );

  for (final change in ['grant', 'mode', 'epoch', 'scope', 'revision', 'app']) {
    test(
      'A stored folder cannot authorize a file with changed $change',
      () async {
        final b = FakeBridge();
        final frame = folder(1);
        final next = live(frame);
        switch (change) {
          case 'grant':
            next['state']['capabilities']['canBrowseMusicFolder'] = false;
          case 'mode':
            next['state']['capabilities']['browseMode'] = 'ui-assisted';
          case 'epoch':
            next['state']['sourceEpoch'] = 'other';
          case 'scope':
            frame['scopeSource'] = Remote.appleMusic;
          case 'revision':
            frame['revision'] = 'old';
          case 'app':
            next['sources'].first['installed'] = false;
        }
        final r = Remote(b)
          ..accept(next)
          ..restoreTab(1);
        addTearDown(r.dispose);
        expect(r.libraryInvalidated, isTrue);
        expect(r.musicFolderLocation, isNull);
        final stale = r.libraryRows.first;
        await r.playItem(
          stale,
          revision: frame['revision'],
          sourceScope: r.scope,
        );
        r.userScrolled(1);
        expect(r.canExtendLibrary, isFalse);
        expect(b.calls, isEmpty);
      },
    );
  }

  test(
    'A new page cannot replace the source binding partway through a directory',
    () async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(live(folder(0)))
        ..restoreTab(1);
      addTearDown(r.dispose);
      r.userScrolled(1);
      final read = r.extendLibrary();
      r.accept(live(folder(1)..['scopeEpoch'] = 'other'));
      await read;
      expect(r.libraryInvalidated, isTrue);
      expect(r.libraryRows, hasLength(25));
      await r.enterTab(1);
      expect(b.calls.last.$2, isEmpty);
    },
  );

  test('Returning through two folders keeps the exact route back', () async {
    final b = FakeBridge();
    final r = Remote(b)..accept(live(directory(folders: true)));
    addTearDown(r.dispose);
    await r.enterTab(1);
    await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
    Json middle() => directory(parent: parent, folders: true);
    r.accept(live(middle()));
    await r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
    Json songs() => directory(parent: 'music:folder:2');
    r.accept(live(songs()));
    b.calls.clear();
    r.accept(live(songs(), phase: 'retrying'));
    r.accept(live(songs()));
    expect(r.canGoBack, isTrue);
    await r.back();
    expect(b.calls.single.$2, {'parent': parent});
    r.accept(live(middle()));
    await r.back();
    expect(b.calls.last.$2, {'parent': null});
    expect(b.calls, hasLength(2));
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final (size, scale) in [
      (const Size(390, 844), 1.0),
      (const Size(844, 390), 1.0),
      (const Size(320, 568), 3.2),
      (const Size(430, 932), 2.8),
    ]) {
      testWidgets(
        '$platform keeps the last row still at $size and $scale text',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final b = FakeBridge();
          final r = Remote(b);
          await tester.pumpWidget(DX340App(remote: r));
          await tester.pumpAndSettle();
          r.accept(live(directory(folders: true)));
          await tester.pump();
          await tester.tap(
            find.byKey(const ValueKey('tab-1')).hitTestable().last,
          );
          await tester.pumpAndSettle();
          await openAlbum(r);
          final read = r.extendLibrary();
          Json last(String phase) {
            final data = live(folder(2), phase: phase);
            data['state']['title'] = 'A long track name for the player bar';
            return data;
          }

          r.accept(last('connected'));
          await read;
          await tester.pumpAndSettle();
          final row = find.text('61.flac');
          final scroll = tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: find.byType(ListView).last,
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
          scroll.jumpTo(scroll.maxScrollExtent);
          await tester.pumpAndSettle();
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          final visible = tester.getRect(row);
          final original = scroll.pixels;
          b.calls.clear();
          r.accept(last('retrying'));
          await tester.pumpAndSettle();
          expect(tester.getRect(row), visible);
          final cancel = find.bySemanticsLabel('Cancel connection');
          final at = tester.getCenter(cancel.hitTestable());
          await tester.dragFrom(visible.center, const Offset(0, 145));
          await tester.pumpAndSettle();
          expect(scroll.pixels, original);
          final hold = await tester.startGesture(at);
          r.accept(last('waiting'));
          await tester.pump();
          expect(tester.getCenter(cancel), at);
          expect(tester.getRect(row), visible);
          r.accept(last('connected'));
          await hold.up();
          await tester.pumpAndSettle();
          expect(tester.getRect(row), visible);
          expect(b.calls, isEmpty);
          expect(r.authorized, isTrue);

          r.accept(last('connecting'));
          await tester.pump();
          final press = await tester.startGesture(tester.getCenter(cancel));
          r.accept(last('retrying'));
          await tester.pump();
          await press.up();
          await tester.pumpAndSettle();
          expect(b.calls.single.$1, 'disconnect');
          expect(r.waitingForFolder, isFalse);
          expect(r.resumeOnOpen, isFalse);
          expect(r.libraryRows, hasLength(12));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
    testWidgets(
      '$platform returns to the same row after a background timeout',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(390, 810);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(live(directory(folders: true)));
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('tab-1')).hitTestable().last,
        );
        await tester.pumpAndSettle();
        await openAlbum(r);
        await tester.pumpAndSettle();
        final row = find.text('15.flac');
        await tester.dragUntilVisible(
          row,
          find.byType(ListView).last,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        final position = tester.getRect(row);
        b.calls.clear();
        r.setForeground(false);
        r.accept(live(folder(1), phase: 'waiting'));
        r.accept(live(folder(1), phase: 'failed'));
        r.setForeground(true);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Cancel connection'), findsNothing);
        expect(find.text('Reconnecting…'), findsNothing);
        r.accept(live(folder(1), phase: 'connecting'));
        await tester.pumpAndSettle();
        expect(row.hitTestable(), findsNothing);
        expect(tester.getRect(row), position);
        r.accept(live(folder(1)));
        await tester.pumpAndSettle();
        expect(tester.getRect(row), position);
        expect(row.hitTestable(), findsOneWidget);
        expect(r.canGoBack, isTrue);
        expect(r.canSearchFolder, isTrue);
        expect(b.calls, isEmpty);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    for (final paintDuringPress in [true, false]) {
      testWidgets(
        '$platform a Library press started offline cannot read on reconnect (paint $paintDuringPress)',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final b = FakeBridge();
          final r = Remote(b);
          await tester.pumpWidget(DX340App(remote: r));
          await tester.pump(const Duration(milliseconds: 500));
          r.accept(live({}, phase: 'retrying'));
          await tester.pump(const Duration(milliseconds: 500));
          final tab = find.byKey(const ValueKey('tab-1')).hitTestable().last;
          await tester.tap(tab);
          await tester.pump(const Duration(milliseconds: 500));
          b.calls.clear();
          final held = await tester.startGesture(tester.getCenter(tab));
          r.accept(live({}));
          if (paintDuringPress) await tester.pump();
          await held.up();
          await tester.pumpAndSettle();
          expect(b.calls, isEmpty);
          await tester.tap(tab);
          await tester.pump();
          expect(b.calls.single.$1, 'browse');
          expect(b.calls.single.$2, isEmpty);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
    testWidgets(
      '$platform a single saved page offers one explicit full-folder read',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(320, 686);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(live(folder(1)));
        await tester.pump();
        b.calls.clear();
        final tab = find.byKey(const ValueKey('tab-1')).hitTestable().last;
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(b.calls, isEmpty);
        final all = find.text('Show entire folder');
        expect(all.hitTestable(), findsOneWidget);
        expect(find.text('25.flac'), findsOneWidget);
        final touch = await tester.startGesture(tester.getCenter(all));
        r.accept(live(folder(1), phase: 'retrying'));
        r.accept(live(folder(1)));
        await touch.up();
        await tester.pumpAndSettle();
        expect(b.calls, isEmpty);
        await tester.tap(all);
        await tester.pump();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'parent': parent});
        r.accept(live(folder(0)));
        await tester.pumpAndSettle();
        expect(all, findsNothing);
        expect(find.text('0.flac'), findsOneWidget);
        expect(find.byTooltip('Search this folder'), findsOneWidget);
        r.accept(live(folder(0)..['invalidated'] = true));
        await tester.pumpAndSettle();
        await tester.tap(tab);
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, isEmpty);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform keeps the same visible row but retires held taps and Back',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(390, 810);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(live(directory(folders: true)));
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('tab-1')).hitTestable().last,
        );
        await tester.pumpAndSettle();
        await openAlbum(r);
        await tester.pumpAndSettle();
        await tester.dragUntilVisible(
          find.text('15.flac'),
          find.byType(ListView).last,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        final row = find.text('15.flac');
        expect(row.hitTestable(), findsOneWidget);
        final original = tester.getRect(row);
        b.calls.clear();
        final held = await tester.startGesture(original.center);
        r.accept(live(folder(1), phase: 'retrying'));
        await tester.pump();
        expect(r.libraryRows, hasLength(50));
        expect(row, findsOneWidget);
        expect(tester.getRect(row), original);
        expect(find.text('25.flac').hitTestable(), findsNothing);
        final cancel = find.bySemanticsLabel('Cancel connection');
        expect(cancel.hitTestable(), findsOneWidget);
        final button = tester.getRect(cancel);
        await held.up();
        for (final phase in ['connecting', 'waiting', 'retrying']) {
          r.accept(live(folder(1), phase: phase));
          await tester.pump(const Duration(milliseconds: 90));
          expect(tester.getRect(row), original);
          expect(tester.getRect(cancel), button);
          await tester.tapAt(original.center);
          await tester.pump();
          expect(b.calls, isEmpty);
        }
        final offline = await tester.startGesture(original.center);
        r.accept(live(folder(1)));
        await tester.pumpAndSettle();
        await offline.up();
        expect(cancel, findsNothing);
        expect(tester.getRect(row), original);
        final back = platform == TargetPlatform.iOS
            ? find.bySemanticsLabel('Back to parent')
            : find.byTooltip('Back to parent');
        final press = await tester.startGesture(tester.getCenter(back));
        r.accept(live(folder(1), phase: 'retrying'));
        r.accept(live(folder(1)));
        await press.up();
        await tester.pumpAndSettle();
        expect(tester.getRect(row), original);
        expect(b.calls, isEmpty);
        await tester.tap(back);
        await tester.pump();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'parent': null});
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    for (final useButton in [false, true]) {
      testWidgets(
        '$platform retry a lost Music request only once via ${useButton ? "the folder button" : "Library"}',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final b = FakeBridge();
          final r = Remote(b);
          await tester.pumpWidget(DX340App(remote: r));
          await tester.pumpAndSettle();
          r.accept(live({}));
          await tester.pump();
          await tester.tap(
            find.byKey(const ValueKey('tab-1')).hitTestable().last,
          );
          await tester.pumpAndSettle();
          b.calls.clear();
          r.accept(live({'loading': true}));
          r.accept(live({}, phase: 'retrying'));
          r.accept(live({}));
          await tester.pumpAndSettle();
          expect(b.calls, isEmpty);
          final retry = find.text('Open Music folders');
          expect(retry.hitTestable(), findsOneWidget);
          await tester.tap(
            useButton
                ? retry
                : find.byKey(const ValueKey('tab-1')).hitTestable().last,
          );
          await tester.pump();
          expect(b.calls.single.$1, 'browse');
          expect(b.calls.single.$2, isEmpty);
          r.accept(live({'loading': true}));
          await tester.pump();
          expect(retry, findsNothing);
          await tester.tap(
            find.byKey(const ValueKey('tab-1')).hitTestable().last,
          );
          r.accept(live(directory()));
          await tester.pumpAndSettle();
          expect(retry, findsNothing);
          await tester.tap(
            find.byKey(const ValueKey('tab-1')).hitTestable().last,
          );
          await tester.pumpAndSettle();
          expect(b.calls, hasLength(1));
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }
}
