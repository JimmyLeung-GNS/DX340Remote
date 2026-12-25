import 'package:dx340_phone/cover_store.dart';
import 'package:dx340_phone/main.dart' show DX340App;
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'cover_store_test.dart' show jpg, other, player, hash, encoded;
import 'remote_test.dart' show FakeBridge;

class _Bridge extends FakeBridge {
  @override
  Future<dynamic> call(String method, [Json args = const {}]) {
    if (method == 'coverCacheDirectory') return Future.value(null);
    return super.call(method, args);
  }
}

Json _page(
  String revision, {
  String section = 'Playlists',
  String? parent,
  int count = 1,
  String? search,
  bool end = true,
}) {
  final page =
      frame(
          revision: revision,
          section: section,
          count: count,
          hasCover: search != null,
          end: end,
        )
        ..['scopeSource'] = Remote.appleMusic
        ..['scopeEpoch'] = 'live-${Remote.appleMusic}'
        ..['collectionId'] = revision
        ..['requestedParent'] = parent;
  if (section == 'Songs') page['appleSongSearch'] = true;
  if (search != null) {
    page['appleSongQuery'] = search;
    page['requestedParent'] = 'ui:search-songs';
    page['items'][0]['title'] = search;
  }
  return page;
}

Future<(Remote, FakeBridge)> _start({
  int count = 1,
  void Function(Json)? change,
}) async {
  final bridge = _Bridge();
  final r = Remote(bridge)..accept(apple(frame: _page('list')));
  addTearDown(r.dispose);
  await r.enterTab(1);
  await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
  final detail = _page(
    'detail',
    section: '',
    parent: bridge.calls.single.$2['parent'],
    count: count,
  );
  change?.call(detail);
  r.accept(apple(frame: detail));
  bridge.calls.clear();
  return (r, bridge);
}

Future<void> _tick() => Future<void>.delayed(Duration.zero);

Future<void> _return(Remote r, FakeBridge b, {int count = 1}) async {
  expect(b.calls.last.$2['section'], 'Playlists');
  r.accept(apple(frame: _page('fresh')));
  await _tick();
  expect(b.calls.last.$2['parent'], 'ui:fresh:0');
  r.accept(
    apple(
      frame: _page(
        'fresh-detail',
        section: '',
        parent: 'ui:fresh:0',
        count: count,
      ),
    ),
  );
  await _tick();
}

Json _scrolled(
  String revision,
  int number,
  String previous,
  List<int> indices, {
  String collection = 'detail',
}) {
  final page = _page(revision, section: '', end: false)
    ..['collectionId'] = collection
    ..['page'] = number
    ..['previousId'] = 'ui:$revision:previous'
    ..['requestedParent'] = 'ui:$previous:scroll'
    ..['nextPage'] = number + 1;
  page['items'] = [
    for (final (i, index) in indices.indexed)
      {
        ...page['items'][0] as Json,
        'id': 'ui:$revision:$i',
        'title': 'Track $index',
        'rowKey': index.toRadixString(16).padLeft(32, '0'),
      }..remove('position'),
  ];
  return page;
}

Future<void> _append(Remote r, Json page) async {
  r.userScrolled(1);
  final more = r.extendLibrary();
  await _tick();
  r.accept(apple(frame: page));
  await more;
}

void _image(Json row) {
  row['thumbKey'] = hash;
  row['thumb'] = encoded;
}

void _seed(Json page) {
  page['nextPage'] = 1;
  page['parent'] = 'ui:${page['revision']}:scroll';
  for (final row in page['items']) {
    _image(row);
  }
}

Json _window(
  String name,
  int number,
  String previous, {
  String collection = 'detail',
}) {
  final first = 4 + (number - 1) * 4;
  final page = _scrolled(name, number, previous, [
    for (var j = 0; j < 5; j++) first + j,
  ], collection: collection);
  for (final row in page['items']) {
    if (!['Track 5', 'Track 9'].contains(row['title'])) _image(row);
  }
  return page;
}

void main() {
  for (final issue in [
    'none',
    'no anchor',
    'repeat',
    'gap',
    'duplicate anchor',
    'no previous',
    'unverified first',
  ]) {
    test(
      'unnumbered playlist covers require a continuous, unique overlap ($issue)',
      () async {
        final (r, b) = await _start(
          count: 5,
          change: (q) {
            _seed(q);
            if (issue == 'unverified first') q['items'][3].remove('position');
            if (issue == 'gap') q['items'][4]['position'] = 7;
            if (issue == 'duplicate anchor') {
              q['items'][0]['title'] = 'Track 4';
              q['items'][0]['rowKey'] = q['items'][4]['rowKey'];
            }
          },
        );
        final page = _scrolled('second', 1, 'detail', [
          if (issue != 'no anchor') 4,
          5,
          6,
          7,
          if (issue == 'repeat') 5,
        ]);
        if (issue == 'no previous') page['previousId'] = null;
        for (final row in page['items']) {
          if (row['title'] != 'Track 5') _image(row);
        }
        await _append(r, page);
        expect(r.libraryInvalidated, isFalse);
        expect(r.libraryRows[5]['position'], isNull);
        expect(r.missingLibraryCovers, issue == 'none' ? 1 : 0);
        expect(b.calls, hasLength(1));
      },
    );
  }

  for (final issue in [
    'none',
    'reordered',
    'stopped',
    'changed prefix',
    'different collection',
    'moved playlist',
  ]) {
    test(
      'revalidates long playlist before assigning covers or scroll offset ($issue)',
      () async {
        final (r, b) = await _start(count: 5, change: _seed);
        await _append(r, _window('two', 1, 'detail'));
        await _append(r, _window('three', 2, 'two'));
        await _append(r, _window('four', 3, 'three'));
        expect(r.libraryRows, hasLength(17));
        expect(r.missingLibraryCovers, 2);
        expect(
          r.libraryRows.skip(5).every((row) => row['position'] == null),
          isTrue,
        );
        final offset = r.listScrollLocation;
        final old = r.listIdentity;
        final done = r.findLibraryCovers(r.listLocation!, visible: [9, 10]);
        await _tick();
        expect(b.calls.last.$2['section'], 'Songs');
        r.accept(apple(frame: _page('songs', section: 'Songs')));
        await _tick();
        for (final i in [9, 5]) {
          expect(b.calls.last.$2['songQuery'], 'Track $i');
          r.accept(
            apple(
              frame: _page('hit$i', section: 'Songs', search: 'Track $i'),
            ),
          );
          await _tick();
        }
        expect(b.calls.last.$2['section'], 'Playlists');
        final list = _page('new');
        if (issue == 'moved playlist') list['items'][0]['position'] = 10;
        r.accept(apple(frame: list));
        await _tick();
        if (issue != 'moved playlist') {
          expect(b.calls.last.$2['parent'], 'ui:new:0');
          final head = _page('back', section: '', parent: 'ui:new:0', count: 5);
          _seed(head);
          if (issue == 'changed prefix') head['items'][0]['rowKey'] = 'a' * 32;
          r.accept(apple(frame: head));
          await _tick();
          if (issue != 'changed prefix') {
            expect(b.calls.last.$2['parent'], 'ui:back:scroll');
            final second = _window(
              'back-two',
              1,
              'back',
              collection: issue == 'different collection' ? 'foreign' : 'back',
            );
            if (issue == 'reordered') second['items'][1]['title'] = 'Changed';
            if (issue == 'stopped') r.stopFindingCovers();
            r.accept(apple(frame: second));
            await _tick();
            if (issue == 'none') {
              expect(b.calls.last.$2['parent'], 'ui:back-two:scroll');
              r.accept(
                apple(
                  frame: _window(
                    'back-three',
                    2,
                    'back-two',
                    collection: 'back',
                  ),
                ),
              );
              await _tick();
              expect(b.calls.last.$2['parent'], 'ui:back-three:scroll');
              r.accept(
                apple(
                  frame: _window(
                    'back-four',
                    3,
                    'back-three',
                    collection: 'back',
                  ),
                ),
              );
            }
          }
        }
        expect(
          await done.timeout(const Duration(seconds: 2)),
          issue == 'none' ? 2 : null,
        );
        expect(b.calls.every((c) => c.$1 == 'browse'), isTrue);
        expect(r.listIdentity, isNot(same(old)));
        if (issue == 'none') {
          expect(r.listScrollLocation, same(offset));
          expect(r.missingLibraryCovers, 0);
          for (final i in [5, 9]) {
            final row = r.libraryRows[i];
            expect(row['position'], isNull);
            expect(r.thumbnail(row), jpg);
            expect(r.thumbnail({...row, 'id': 'ui:fake'}), isNull);
            expect(r.thumbnail({...row, 'rowKey': 'f' * 32}), isNull);
          }
        } else {
          expect(r.listScrollLocation, isNot(same(offset)));
          if (r.libraryRows.length > 5) {
            expect(r.thumbnail(r.libraryRows[5]), isNull);
          }
        }
      },
    );
  }
  for (final conflict in [false, true]) {
    test(
      'Back to a later playlist viewport restores only unambiguous positions ($conflict)',
      () async {
        final b = _Bridge();
        final r = Remote(b)
          ..accept(apple(frame: _page('list', count: 8, end: false)));
        addTearDown(r.dispose);
        await r.enterTab(1);
        Json window(String name, {int? offset}) {
          final data = _page(name, count: 8, end: false)
            ..['previousId'] = 'ui:$name:previous';
          for (var i = 0; i < 8; i++) {
            final row = data['items'][i];
            row['rowKey'] = (i + 8).toRadixString(16).padLeft(32, '0');
            row['title'] = 'More $i';
            if (offset == null) {
              row.remove('position');
            } else {
              row['position'] = i + offset;
            }
          }
          return data;
        }

        r.userScrolled(1);
        final more = r.extendLibrary();
        final second = window('more', offset: 8)
          ..['page'] = 1
          ..['nextPage'] = 2
          ..['collectionId'] = 'list'
          ..['requestedParent'] = 'ui:list:scroll';
        second['items'][5].addAll({'thumbKey': hash, 'thumb': encoded});
        r.accept(apple(frame: second));
        await more;
        expect(r.thumbnail(r.libraryRows[13]), jpg);
        if (conflict) {
          r.accept(apple(frame: window('moved', offset: 10)));
        }
        final back = window('back')..['requestedParent'] = 'ui:detail:back';
        r.accept(apple(frame: back));
        expect(r.fromBeginning, isFalse);
        expect(r.thumbnail(r.libraryRows[5]), conflict ? null : jpg);
        expect(r.libraryRows[5]['position'], isNull);
      },
    );
  }

  test(
    'scrolling forward then rewinding before opening a playlist keeps the first page proof',
    () async {
      final b = _Bridge();
      final list = _page('list', count: 8, end: false);
      list['items'][5].addAll({'thumbKey': hash, 'thumb': encoded});
      final r = Remote(b)..accept(apple(frame: list));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final reading = r.extendLibrary();
      final next =
          _page('page2', count: 8, end: false, parent: 'ui:list:scroll')
            ..['page'] = 1
            ..['collectionId'] = 'list'
            ..['nextPage'] = 2
            ..['previousId'] = 'ui:page2:previous';
      for (var i = 0; i < 8; i++) {
        final row = next['items'][i];
        row['title'] = 'Track ${i + 8}';
        row['rowKey'] = (i + 8).toRadixString(16).padLeft(32, '0');
        row['position'] = i + 8;
      }
      r.accept(apple(frame: next));
      await reading;
      expect(r.libraryRows, hasLength(16));
      final opening = r.activateRow(r.listIdentity!, 7, r.libraryRows[7]);
      expect(b.calls.last.$2['parent'], 'ui:page2:previous');
      final again = _page(
        'rewound',
        count: 8,
        end: false,
        parent: 'ui:page2:previous',
      )..['collectionId'] = 'list';
      r.accept(apple(frame: again));
      await opening;
      expect(b.calls.last.$2['parent'], 'ui:rewound:7');
      final detail = _page('detail', section: '', parent: 'ui:rewound:7')
        ..['title'] = 'Track 7'
        ..['thumbKey'] = hash
        ..['thumb'] = encoded;
      r.accept(apple(frame: detail));
      await r.back();
      final back = _page(
        'back',
        count: 8,
        end: false,
        parent: 'ui:detail:back',
      );
      for (final row in back['items']) {
        row.remove('position');
      }
      r.accept(apple(frame: back));
      expect(r.thumbnail(r.libraryRows[5]), jpg);
      expect(r.thumbnail(r.libraryRows[7]), jpg);
      expect(r.libraryRows[7]['position'], isNull);
      expect(b.calls.every((c) => c.$1 == 'browse'), isTrue);
    },
  );

  for (final why in [
    'same order',
    'moved',
    'new label',
    'duplicate',
    'wrong source',
    'partial positions',
    'new player',
    'different page size',
    'changed end',
    'cleared',
  ]) {
    test('Back may omit playlist positions, $why', () async {
      final b = _Bridge();
      final list = _page('list', count: 8);
      list['items'][5].addAll({'thumbKey': hash, 'thumb': encoded});
      final r = Remote(b)..accept(apple(frame: list));
      addTearDown(r.dispose);
      await r.enterTab(1);
      expect(r.thumbnail(r.libraryRows[5]), jpg);
      await r.activateRow(r.listIdentity!, 6, r.libraryRows[6]);
      final detail = _page('detail', section: '', parent: 'ui:list:6')
        ..['title'] = 'Track 6'
        ..['thumbKey'] = hash
        ..['thumb'] = encoded;
      r.accept(apple(frame: detail));
      expect(r.collectionCover, jpg);
      await r.back();
      if (why == 'cleared') await r.clearCovers();
      final back = _page(
        'back',
        count: why == 'different page size' ? 7 : 8,
        end: why != 'changed end',
        parent: 'ui:detail:back',
      );
      final items = back['items'];
      for (final row in items) {
        row.remove('position');
      }
      if (why == 'moved') {
        final tmp = items[2];
        items[2] = items[3];
        items[3] = tmp;
      }
      if (why == 'new label') items[1]['rowKey'] = 'e' * 32;
      if (why == 'duplicate') items[1]['rowKey'] = items[2]['rowKey'];
      if (why == 'partial positions') items[0]['position'] = 0;
      if (why == 'wrong source') back['scopeSource'] = Remote.mango;
      r.accept(apple(frame: back, scope: why == 'new player' ? other : player));
      expect(r.libraryRows[6]['position'], isNull);
      expect(r.thumbnail(r.libraryRows[5]), why == 'same order' ? jpg : null);
      expect(r.thumbnail(r.libraryRows[6]), why == 'same order' ? jpg : null);
      expect(r.thumbnail({...r.libraryRows[6], 'id': 'fake'}), isNull);
      expect(b.calls.every((c) => c.$1 == 'browse'), isTrue);
    });
  }

  test(
    'finds missing playlist pictures by checked header without playing',
    () async {
      final b = _Bridge();
      final r = Remote(b)..accept(apple(frame: _page('list', count: 2)));
      addTearDown(r.dispose);
      await r.enterTab(1);
      expect(r.missingLibraryCovers, 2);
      final done = r.findLibraryCovers(r.listLocation!);
      await _tick();
      for (var i = 0; i < 2; i++) {
        expect(b.calls.last.$2['section'], 'Playlists');
        r.accept(apple(frame: _page('fresh$i', count: 2)));
        await _tick();
        final id = 'ui:fresh$i:$i';
        expect(b.calls.last.$2['parent'], id);
        final detail = _page('detail$i', section: '', parent: id)
          ..['title'] = 'Track $i';
        if (i == 1) detail.addAll({'thumbKey': hash, 'thumb': encoded});
        r.accept(apple(frame: detail));
        await _tick();
      }
      r.accept(apple(frame: _page('end', count: 2)));
      expect(await done, 1);
      expect(r.thumbnail(r.libraryRows[0]), isNull);
      expect(r.thumbnail(r.libraryRows[1]), jpg);
      expect(b.calls.map((c) => c.$1), List.filled(5, 'browse'));
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform playlist cover action asks before navigating, and Stop ends the batch',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(320, 690);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = _Bridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: _page('first', count: 8)));
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        b.calls.clear();
        final action = platform == TargetPlatform.iOS
            ? find.byWidgetPredicate(
                (w) => w is Icon && w.semanticLabel == 'Find missing covers',
              )
            : find.byTooltip('Find missing covers');
        await t.tap(action);
        await t.pumpAndSettle();
        expect(find.textContaining('can wake the player'), findsOneWidget);
        expect(find.textContaining('up to 4 playlists'), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        await t.tap(action);
        await t.pumpAndSettle();
        await t.tap(find.text('Find covers'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(b.calls.single.$2['section'], 'Playlists');
        expect(r.findingCovers, isTrue);
        await t.tap(find.text('Stop'));
        await t.pump();
        r.accept(apple(frame: _page('second', count: 8)));
        await t.pumpAndSettle();
        expect(r.findingCovers, isFalse);
        expect(b.calls, hasLength(1));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
  test(
    'bounds searches and returns via a fresh playlist ID without selecting tracks',
    () async {
      final (r, b) = await _start(count: 7);
      expect(r.missingLibraryCovers, 4);
      final location = r.listLocation!;
      final done = r.findLibraryCovers(location);
      await _tick();
      expect(r.findingCovers, isTrue);
      expect(await r.findLibraryCovers(location), isNull);
      expect(b.calls.single.$2['section'], 'Songs');
      r.accept(apple(frame: _page('songs', section: 'Songs')));
      await _tick();
      for (var i = 0; i < 4; i++) {
        expect(b.calls.last.$2['songQuery'], 'Track $i');
        expect(b.calls.last.$2['parent'], 'ui:search-songs');
        r.accept(
          apple(
            frame: _page('found$i', section: 'Songs', search: 'Track $i'),
          ),
        );
        await _tick();
      }
      await _return(r, b, count: 7);
      expect(await done, 4);
      expect(r.findingCovers, isFalse);
      expect(r.missingLibraryCovers, 3);
      for (var i = 0; i < 7; i++) {
        expect(r.thumbnail(r.libraryRows[i]), i < 4 ? jpg : null);
      }
      expect(b.calls, hasLength(7));
      expect(b.calls.every((c) => c.$1 == 'browse'), isTrue);
      expect(await r.findLibraryCovers(location), isNull);
    },
  );

  for (final extra in ['another artist', 'live version', 'same song']) {
    test('a playlist search containing $extra checks the full label', () async {
      final (r, b) = await _start();
      final done = r.findLibraryCovers(r.listLocation!);
      await _tick();
      r.accept(apple(frame: _page('songs', section: 'Songs')));
      await _tick();
      final page = _page('hit', section: 'Songs', search: 'Track 0', count: 2);
      final items = page['items'] as List;
      items[1]['title'] = extra == 'live version'
          ? 'Track 0 (Live)'
          : 'Track 0';
      if (extra == 'another artist') items[1]['subtitle'] = 'Second artist';
      items[0]['position'] = 1;
      items[1]['position'] = 0;
      page['items'] = items.reversed.toList();
      r.accept(apple(frame: page));
      await _tick();
      await _return(r, b);
      expect(await done, extra == 'same song' ? 0 : 1);
      expect(
        r.thumbnail(r.libraryRows.single),
        extra == 'same song' ? null : jpg,
      );
      expect(b.calls.map((c) => c.$1), List.filled(4, 'browse'));
    });
  }
  for (final why in [
    'ambiguous',
    'partial',
    'wrong artist',
    'truncated title',
    'unknown hash',
    'invalid thumb',
  ]) {
    test('saves nothing when the search is $why', () async {
      final (r, b) = await _start();
      final done = r.findLibraryCovers(r.listLocation!);
      await _tick();
      r.accept(apple(frame: _page('songs', section: 'Songs')));
      await _tick();
      final result = _page(
        'hit',
        section: 'Songs',
        search: 'Track 0',
        count: why == 'ambiguous' ? 2 : 1,
        end: why != 'partial',
      );
      final row = result['items'][0];
      if (why == 'ambiguous') result['items'][1]['title'] = 'Track 0';
      if (why == 'wrong artist') row['subtitle'] = 'Different';
      if (why == 'truncated title') row['title'] = 'Track';
      if (why == 'unknown hash') row['rowKey'] = 'unverified';
      if (why == 'invalid thumb') row['thumb'] = 'AA==';
      r.accept(apple(frame: result));
      await _tick();
      await _return(r, b);
      expect(await done, 0);
      expect(r.thumbnail(r.libraryRows.first), isNull);
    });
  }

  test(
    'does not assume recording identity for repeated titles and unpositioned rows',
    () async {
      final (r, b) = await _start(
        count: 3,
        change: (page) {
          page['items'][1]['title'] = 'Track 0';
          page['items'][2].remove('position');
        },
      );
      expect(r.missingLibraryCovers, 0);
      expect(await r.findLibraryCovers(r.listLocation!), isNull);
      expect(b.calls, isEmpty);
    },
  );

  for (final why in [
    'stop',
    'another player',
    'wrong reply',
    'lost approval',
    'changed epoch',
    'disabled previews',
  ]) {
    test(
      'stops on $why before another search or opening a collection',
      () async {
        final (r, b) = await _start(count: 2);
        final parent = CoverStore.slot('Playlists', _page('list')['items'][0]);
        final slot = CoverStore.playlistTrackSlot(parent, r.libraryRows.first);
        final done = r.findLibraryCovers(r.listLocation!);
        await _tick();
        r.accept(apple(frame: _page('songs', section: 'Songs')));
        await _tick();
        expect(b.calls, hasLength(2));
        if (why == 'stop') r.stopFindingCovers();
        final result = _page('hit', section: 'Songs', search: 'Track 0');
        if (why == 'wrong reply') result['requestedParent'] = 'ui:elsewhere';
        if (why == 'changed epoch') result['scopeEpoch'] = 'new';
        r.accept(
          apple(
            frame: result,
            scope: why == 'another player' ? other : player,
            authorized: why != 'lost approval',
            covers: why != 'disabled previews',
          ),
        );
        expect(await done.timeout(const Duration(seconds: 2)), isNull);
        expect(b.calls, hasLength(2));
        expect(r.covers.lookup(player, '', slot: slot), isNull);
        expect(r.findingCovers, isFalse);
      },
    );
  }

  test('a moved playlist cannot be opened using the old identity', () async {
    final (r, b) = await _start();
    int warnings = 0;
    final done = r.findLibraryCovers(
      r.listLocation!,
      onInterrupted: () => warnings++,
    );
    await _tick();
    r.accept(apple(frame: _page('songs', section: 'Songs')));
    await _tick();
    r.accept(
      apple(
        frame: _page('hit', section: 'Songs', search: 'Track 0'),
      ),
    );
    await _tick();
    final moved = _page('fresh');
    moved['items'][0]['position'] = 7;
    r.accept(apple(frame: moved));
    expect(await done, isNull);
    expect(warnings, 1);
    expect(b.calls.last.$2['section'], 'Playlists');
    expect(b.calls, hasLength(3));
  });
}
