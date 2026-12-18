import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge, snapshot;

Json assisted(
  String revision,
  int number,
  List<int> indexes, {
  String? from,
  bool end = false,
  bool positions = true,
  String? view,
  String collection = 'songs',
  bool folders = false,
  Set<int> repeats = const {},
}) {
  return {
    'continuous': true,
    'collectionId': collection,
    'revision': revision,
    'viewRevision': ?view,
    'page': number,
    'title': 'Songs',
    'uiAssisted': true,
    'parent': end ? 'ui:current' : 'ui:$revision:scroll',
    'nextPage': end ? null : number + 1,
    'previousId': number > 0 ? 'ui:$revision:previous' : null,
    'requestedParent': from,
    'backId': 'ui:$revision:back',
    'items': [
      for (final index in indexes)
        {
          'id': 'ui:$revision:$index',
          'rowKey': repeats.contains(index) ? 'repeat' : 'key$index',
          'title': repeats.contains(index) ? 'Duplicate' : 'Track $index',
          'subtitle': 'Artist',
          'browsable': folders,
          'playable': !folders,
          if (positions) 'position': index,
        },
    ],
  };
}

Json local(
  int n, {
  String? parent,
  String collection = 'dir',
  int count = 44,
  bool folders = false,
}) => {
  'musicFolder': true,
  'continuous': true,
  'collectionId': collection,
  'parent': parent ?? 'music:root',
  'requestedParent': parent ?? (n > 0 ? 'music:root' : null),
  'revision': 'epoch',
  'title': 'Music',
  'page': n,
  'nextPage': (n + 1) * 25 < count ? n + 1 : null,
  'total': count,
  'items': [
    for (var i = n * 25; i < (n + 1) * 25 && i < count; i++)
      {
        'id': folders ? 'music:folder:$i' : 'mango-ui:music:$i',
        'title': folders ? 'Folder $i' : '$i.flac',
        'subtitle': folders ? 'Folder' : 'Mango Player',
        'browsable': folders,
        'playable': !folders,
      },
  ],
};

Json apple(Json frame, {bool pending = false}) =>
    page(source: Remote.appleMusic, library: frame, pending: pending);

Future<Remote> openApple(FakeBridge bridge, Json frame) async {
  final remote = Remote(bridge)..accept(apple({}));
  addTearDown(remote.dispose);
  await remote.enterTab(1);
  expect(bridge.calls, isEmpty);
  await remote.root();
  remote.accept(apple(frame));
  bridge.calls.clear();
  return remote;
}

Future<void> appendApple(Remote r, Json frame) async {
  final request = r.extendLibrary();
  expect(r.appending, isTrue);
  r.accept(apple({'loading': true}));
  r.accept(apple(frame));
  await request;
  expect(r.appending, isFalse);
}

Json directory({
  String? parent,
  int number = 0,
  int count = 3,
  bool folders = false,
}) => local(number, parent: parent, count: count, folders: folders)
  ..addAll({
    'scopeSource': Remote.mango,
    'scopeEpoch': 'live-${Remote.mango}',
    'revision': 'live-${Remote.mango}',
  });

void main() {
  test('Reload reads the same directory at page zero and keeps Back', () async {
    final b = FakeBridge();
    final r = Remote(b)..accept(page(library: directory(folders: true)));
    addTearDown(r.dispose);
    await r.enterTab(1);
    final root = r.musicFolderLocation!;
    await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
    const parent = 'music:folder:1';
    r.accept(page(library: directory(parent: parent, count: 36)));
    final location = r.musicFolderLocation!;
    final more = r.extendLibrary();
    await r.reloadMusicFolder(location);
    expect(b.calls.last.$2, {'parent': parent, 'page': 1});
    r.accept(page(library: directory(parent: parent, count: 36, number: 1)));
    await more;
    expect(r.libraryRows.length, 36);
    final held = r.listIdentity!;
    final file = r.libraryRows.first;
    b.calls.clear();
    await r.reloadMusicFolder(root);
    expect(b.calls, isEmpty);
    await r.reloadMusicFolder(location);
    expect(r.libraryRows, isEmpty);
    r.accept(page(library: directory(parent: parent)));
    await r.activateRow(held, 0, file);
    await r.reloadMusicFolder(location);
    expect(r.libraryRows.length, 3);
    expect(b.calls.single.$1, 'browse');
    expect(b.calls.single.$2, {'parent': parent});
    await r.back();
    expect(b.calls.last.$2, {'parent': null});
  });

  test('Music root reload never sends a continuation handle', () async {
    final b = FakeBridge();
    final r = Remote(b)..accept(page(library: directory(number: 1, count: 40)));
    addTearDown(r.dispose);
    await r.enterTab(1);
    await r.reloadMusicFolder(r.musicFolderLocation!);
    expect(b.calls.single.$1, 'browse');
    expect(b.calls.single.$2, isEmpty);
  });

  test('Music refresh rejects obsolete actions and mismatched pages', () async {
    const parent = 'music:folder:1';
    Json here() => directory(parent: parent);
    final b = FakeBridge();
    final r = Remote(b)..accept(page(library: here()));
    addTearDown(r.dispose);
    await r.enterTab(1);
    final old = r.musicFolderLocation!;
    r.setForeground(false);
    await r.reloadMusicFolder(old);
    r.setForeground(true);
    r.restoreTab(0);
    await r.reloadMusicFolder(old);
    r.restoreTab(1);
    r.accept(page(library: here(), pending: true));
    await r.reloadMusicFolder(old);
    for (final change in [
      page(library: here()..['invalidated'] = true),
      page(library: here(), browse: false),
      page(library: here(), authorized: false),
      page(library: here(), source: Remote.appleMusic),
      page(library: here()..['scopeEpoch'] = 'previous'),
      page(library: here()..['revision'] = 'different'),
      page(library: here()..['scopeSource'] = Remote.appleMusic),
      page(library: here()..['requestedParent'] = 'music:folder:2'),
      page(library: here()..['uiAssisted'] = true),
      page(library: directory(parent: 'mango-ui:music:1')),
      page(library: directory(parent: 'music:folder:')),
    ]) {
      r.accept(change);
      expect(r.musicFolderLocation, isNull);
      await r.reloadMusicFolder(old);
    }
    r.accept(page(library: here()));
    await r.reloadMusicFolder(old);
    expect(b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send'), isEmpty);
  });

  test(
    'Music root continuation supplies music:root and preserves a held first-row tap',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge)..accept(page());
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.accept(page(library: local(0)));
      final first = r.libraryRows.first;
      final id = r.listIdentity!;
      final more = r.extendLibrary();
      await r.extendLibrary();
      expect(bridge.calls.length, 2);
      expect(bridge.calls.last.$2, {'parent': 'music:root', 'page': 1});
      r.accept(page(library: {'loading': true}));
      expect(r.libraryRows.length, 25);
      final tap = r.activateRow(id, 0, first);
      await r.activateRow(id, 1, r.libraryRows[1]);
      expect(r.locatingIndex, 0);
      r.accept(page(library: local(1)));
      await more;
      await tap;
      expect(r.libraryRows.length, 44);
      expect(r.libraryRows.first, same(first));
      expect(r.libraryRows.last['title'], '43.flac');
      expect(r.canExtendLibrary, isFalse);
      expect(bridge.calls.where((c) => c.$1 == 'send').single.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'mango-ui:music:0', 'revision': 'epoch'},
      });
    },
  );

  test(
    'Back from a folder on a later page restores access to the start',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(page());
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.accept(page(library: local(0, folders: true)));
      final read = r.extendLibrary();
      r.accept(page(library: local(1, folders: true)));
      await read;
      await r.activateRow(r.listIdentity!, 32, r.libraryRows[32]);
      expect(b.calls.last.$2, {'parent': 'music:folder:32'});
      r.accept(page(library: local(0, parent: 'music:folder:32', count: 2)));
      await r.back();
      expect(b.calls.last.$2, {'parent': null});
    },
  );

  test('No merging when another file replaced an offscreen row', () async {
    final b = FakeBridge();
    final r = Remote(b)..accept(page());
    addTearDown(r.dispose);
    await r.enterTab(1);
    r.accept(page(library: local(0)));
    final more = r.extendLibrary();
    final tap = r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
    r.accept(page(library: local(1, collection: 'changed')));
    await more;
    await tap;
    expect(r.libraryInvalidated, isTrue);
    expect(r.libraryRows.length, 25);
    expect(b.calls.where((c) => c.$1 == 'send'), isEmpty);
  });

  test('Assisted overlaps retain separate copies of repeated songs', () async {
    final b = FakeBridge();
    const repeats = {1, 2, 3};
    final r = await openApple(b, assisted('a', 0, [0, 1, 2], repeats: repeats));
    final initial = r.listIdentity!;
    await appendApple(
      r,
      assisted('b', 1, [2, 3, 4], from: 'ui:a:scroll', repeats: repeats),
    );
    expect(r.listIdentity, same(initial));
    expect(r.libraryRows.map((row) => row['title']), [
      'Track 0',
      'Duplicate',
      'Duplicate',
      'Duplicate',
      'Track 4',
    ]);
    await r.activateRow(initial, 3, r.libraryRows[3]);
    expect(b.calls.last.$2['args'], {'item': 'ui:b:3', 'revision': 'b'});
  });

  test(
    'An early row is resolved in a fresh backward viewport, dispatched once, and can scroll back to the frontier',
    () async {
      final b = FakeBridge();
      final r = await openApple(
        b,
        assisted('a', 0, [0, 1, 2], positions: false),
      );
      final first = r.libraryRows.first;
      final id = r.listIdentity!;
      await appendApple(
        r,
        assisted('b', 1, [1, 2, 3, 4], from: 'ui:a:scroll', positions: false),
      );
      expect(r.libraryRows.length, 5);
      final pending = r.activateRow(id, 0, first);
      expect(b.calls.last.$2, {'parent': 'ui:b:previous', 'page': 0});
      expect(r.locating, isTrue);
      r.accept(apple({'loading': true}));
      await r.activateRow(id, 1, r.libraryRows[1]);
      r.accept(
        apple(
          assisted('c', 0, [0, 1], from: 'ui:b:previous', positions: false),
        ),
      );
      await pending;
      expect(b.calls.where((c) => c.$1 == 'send').single.$2['args'], {
        'item': 'ui:c:0',
        'revision': 'c',
      });
      expect(r.libraryRows.length, 5);
      final onward = r.extendLibrary();
      r.accept(
        apple(
          assisted('d', 1, [1, 2, 3, 4], from: 'ui:c:scroll', positions: false),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.last.$2, {'parent': 'ui:d:scroll', 'page': 2});
      r.accept(
        apple(
          assisted(
            'e',
            2,
            [4, 5, 6],
            from: 'ui:d:scroll',
            end: true,
            positions: false,
          ),
        ),
      );
      await onward;
      expect(r.libraryRows.length, 7);
      expect(r.listHasMore, isFalse);
      expect(r.libraryRows.first, same(first));
    },
  );

  test(
    'A cached album opens only via its replacement browse control',
    () async {
      final b = FakeBridge();
      final r = await openApple(b, assisted('a', 0, [0, 1], folders: true));
      await appendApple(
        r,
        assisted('b', 1, [2, 3], from: 'ui:a:scroll', folders: true, end: true),
      );
      final tap = r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      r.accept(
        apple(assisted('c', 0, [0, 1], from: 'ui:b:previous', folders: true)),
      );
      await tap;
      expect(b.calls.last, isA<(String, Json)>());
      expect(b.calls.last.$2, {'parent': 'ui:c:0'});
      expect(b.calls.every((call) => call.$1 == 'browse'), isTrue);
    },
  );

  test(
    'Playback renewal keeps list location but drops a held gesture from before renewal',
    () async {
      final b = FakeBridge();
      final r = await openApple(b, assisted('a', 0, [0, 1, 2]));
      final id = r.listIdentity!, location = r.listLocation;
      final row = r.libraryRows[1];
      r.accept(apple(assisted('b', 0, [0, 1, 2], view: 'a')));
      expect(r.listLocation, same(location));
      expect(r.listIdentity, isNot(same(id)));
      await r.activateRow(id, 1, row);
      expect(b.calls, isEmpty);
      await r.activateRow(r.listIdentity!, 1, row);
      expect(b.calls.single.$2['args'], {'item': 'ui:b:1', 'revision': 'b'});
    },
  );

  for (final reason in [
    'collection',
    'wrong parent',
    'reused revision',
    'overlap',
    'changed title',
    'page',
    'empty',
    'ambiguous',
  ]) {
    test('Rejects $reason before any cached action can be sent', () async {
      final b = FakeBridge();
      final duplicate = reason == 'ambiguous';
      final r = await openApple(
        b,
        assisted(
          'a',
          0,
          [0, 1, 2],
          positions: !duplicate,
          repeats: duplicate ? {1, 2} : {},
        ),
      );
      final read = r.extendLibrary();
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      final next = assisted(
        'b',
        1,
        [2, 3, 4],
        from: 'ui:a:scroll',
        positions: !duplicate,
        repeats: duplicate ? {2, 3} : {},
      );
      switch (reason) {
        case 'collection':
          next['collectionId'] = 'new';
        case 'wrong parent':
          next['requestedParent'] = 'ui:q:scroll';
        case 'reused revision':
          next['revision'] = 'a';
        case 'overlap':
          next['items'][0]['rowKey'] = 'changed';
        case 'changed title':
          next['title'] = 'Other list';
        case 'page':
          next['page'] = 3;
        case 'empty':
          next['items'] = [];
      }
      r.accept(apple(next));
      await read;
      await tap;
      expect(r.libraryInvalidated, isTrue);
      expect(b.calls.length, 1);
      expect(r.libraryRows.length, 3);
      expect(r.busy, isFalse);
    });
  }

  for (final reason in [
    'navigation',
    'background',
    'revoked',
    'mutation',
    'epoch',
    'timeout',
    'failure',
    'expired',
  ]) {
    testWidgets('A delayed read cannot play after $reason', (tester) async {
      final b = FakeBridge();
      final r = await openApple(b, assisted('a', 0, [0, 1]));
      await appendApple(r, assisted('b', 1, [2, 3], from: 'ui:a:scroll'));
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(r.locating, isTrue);
      final next = assisted('c', 0, [0, 1], from: 'ui:b:previous');
      switch (reason) {
        case 'navigation':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'revoked':
          r.accept(page(source: Remote.appleMusic, authorized: false));
        case 'mutation':
          r.accept(apple({'loading': true}, pending: true));
        case 'epoch':
          final changed = apple(next);
          changed['state']['sourceEpoch'] = 'other';
          r.accept(changed);
        case 'timeout':
          await tester.pump(const Duration(seconds: 26));
        case 'failure':
          r.accept(page(source: Remote.appleMusic, browse: false));
        case 'expired':
          r.accept(apple({...next, 'invalidated': true}));
      }
      r.accept(apple(next));
      await tap;
      expect(b.calls.map((c) => c.$1), ['browse', 'browse']);
      expect(r.busy, isFalse);
      expect(r.appending, isFalse);
    });
  }

  Json queuePage(
    int offset,
    int count, {
    String revision = 'q',
    int total = 101,
    bool loading = false,
  }) =>
      snapshot(
          caps: {
            'canReadQueue': true,
            'continuousQueue': true,
            'canPlayQueueItem': true,
          },
        )
        ..['queueLoading'] = loading
        ..['queueRevision'] = revision
        ..['queuePage'] = {
          'offset': offset,
          'total': total,
          'nextOffset': offset + count < total ? offset + count : null,
        }
        ..['queue'] = [
          for (int i = offset; i < offset + count; i++)
            {'id': '$i', 'title': 'Song $i'},
        ];

  test(
    'A 101-item queue needs no paging buttons and survives a repeated native snapshot',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(queuePage(0, 50));
      addTearDown(r.dispose);
      await r.enterTab(2);
      await r.extendQueue();
      await r.extendQueue();
      expect(b.calls.single.$2['args'], {'offset': 50, 'revision': 'q'});
      r.accept(queuePage(0, 50, loading: true));
      r.accept(queuePage(50, 50));
      r.accept(queuePage(50, 50));
      expect(r.queue.length, 100);
      await r.extendQueue();
      expect(b.calls.last.$2['args'], {'offset': 100, 'revision': 'q'});
      r.accept(queuePage(50, 50, loading: true));
      expect(r.queue.length, 100);
      r.accept(queuePage(100, 1));
      expect(r.queue.length, 101);
      expect(r.queueOffset, 0);
      expect(r.canExtendQueue, isFalse);
      final row = r.queue.first;
      r.accept(queuePage(0, 12, revision: 'changed', total: 12));
      await r.playQueue(row, revision: 'q');
      expect(r.queue.length, 12);
      expect(b.calls.length, 2);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform refresh in the Music title bar only reads this folder',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(page());
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        const id = 'music:folder:2';
        r.accept(
          page(
            library: directory(
              parent: id,
            )..['title'] = 'A very long artist and album title with tour dates',
          )..['status'] = 'List changed. Reload the folder.',
        );
        await tester.pumpAndSettle();
        b.calls.clear();
        final button = platform == TargetPlatform.iOS
            ? find.byIcon(CupertinoIcons.refresh)
            : find.byTooltip('Reload folder');
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'parent': id});
        expect(button, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform keeps the first Music file under the finger across playback updates',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(370, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        Json folder(String title, {bool pending = false}) {
          final value = page(
            library: local(0, parent: 'music:folder:2', count: 15),
            pending: pending,
          );
          value['state'].addAll({
            'title': title,
            'artist': title.isEmpty ? '' : 'Test artist',
            'playing': title.isNotEmpty,
            'playbackState': title.isNotEmpty ? 3 : 1,
          });
          return value;
        }

        r.accept(folder('Previous album'));
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        b.calls.clear();
        final first = find.text('0.flac');
        final second = find.text('1.flac');
        final firstBounds = tester.getRect(first);
        final secondBounds = tester.getRect(second);
        void checkPositions() {
          expect(tester.getRect(first), firstBounds);
          expect(tester.getRect(second), secondBounds);
        }

        // A source can briefly clear the current title during an audio change.
        final touch = await tester.startGesture(firstBounds.center);
        r.accept(folder(''));
        await tester.pump();
        checkPositions();
        r.accept(folder('Previous album'));
        await tester.pump();
        checkPositions();
        await touch.up();
        r.accept(folder('Previous album', pending: true));
        await tester.pump();
        checkPositions();
        expect(r.rowPending(0), isTrue);
        await tester.tapAt(secondBounds.center);
        await tester.pump();
        expect(b.calls.single.$1, 'send');
        expect(b.calls.single.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'mango-ui:music:0', 'revision': 'epoch'},
        });
        r.accept(folder('First track'));
        await tester.pumpAndSettle();
        checkPositions();
        expect(b.calls, hasLength(1));
        await tester.tap(second);
        await tester.pumpAndSettle();
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2['args']['item'], 'mango-ui:music:1');
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform fills the list, appends without moving rows and never needs Show more',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(370, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(apple({}));
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Apple Music'));
        await tester.pump();
        r.accept(apple(assisted('a', 0, [0, 1, 2])));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 70));
        final row = find.text('Track 1');
        expect(row, findsOneWidget);
        final rect = tester.getRect(row);
        expect(b.calls.last.$2, {'parent': 'ui:a:scroll', 'page': 1});
        r.accept(apple({'loading': true}));
        await tester.pump();
        expect(tester.getRect(row), rect);
        expect(find.text('Show more'), findsNothing);
        r.accept(
          apple(
            assisted('b', 1, [
              for (int i = 1; i < 18; i++) i,
            ], from: 'ui:a:scroll'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(row), rect);
        expect(r.libraryRows.length, 18);
        await tester.timedDrag(
          row,
          const Offset(0, -1100),
          const Duration(milliseconds: 400),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(b.calls.last.$2, {'parent': 'ui:b:scroll', 'page': 2});
        r.accept(
          apple(assisted('c', 2, [17, 18, 19], from: 'ui:b:scroll', end: true)),
        );
        await tester.pumpAndSettle();
        expect(r.libraryRows.length, 20);
        expect(find.text('Show more'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
