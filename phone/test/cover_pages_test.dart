import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dx340_phone/cover_store.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'continuous_library_test.dart' show assisted;
import 'cover_store_test.dart' show player, other, variant, digest;
import 'remote_test.dart' show FakeBridge;
import 'save_section_test.dart' show batchPage;

String _hash(int n) => digest(variant(n));
String _short(int n) => _hash(n).substring(0, 16);

void _add(CoverStore store, int n, {String? scope, String slot = ''}) {
  store.accept(scope ?? player, _hash(n), base64Encode(variant(n)), slot: slot);
}

void _fill(CoverStore store) {
  for (var n = 100; n < 205; ++n) {
    _add(store, n);
  }
}

class _Bridge extends FakeBridge {
  _Bridge(this.dir);
  final Directory dir;
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async =>
      method == 'coverCacheDirectory' ? dir.path : super.call(method, args);
}

void main() {
  late Directory dir;
  late File index;
  CoverStore store({int limit = 512}) =>
      CoverStore(() async => dir.path, limit: limit);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dx340-pages-');
    index = File.fromUri(dir.uri.resolve('cover-pages-v1.json'));
  });
  tearDown(() async => dir.delete(recursive: true));

  test('a full cache restores only the last 512 verified covers', () async {
    // Use the production limits. Fill more pages than the phone can keep
    // and let each batch reach disk before the next one replaces its slots.
    final c = CoverStore(() async => dir.path);
    await c.start();
    for (var page = 0; page < 160; page++) {
      final first = page * 4;
      for (var i = first; i < first + 4; i++) {
        _add(c, i);
      }
      c.rememberPage(player, 'Albums', page, [
        for (var i = first; i < first + 4; i++) _hash(i),
      ]);
      if (page % 8 == 7) await c.settled;
    }
    await c.settled;
    expect(c.savedCount, 512);
    expect(
      dir.listSync().where((f) => f.path.endsWith('.jpg')),
      hasLength(512),
    );
    expect(jsonDecode(await index.readAsString()), hasLength(128));

    final next = CoverStore(() async => dir.path);
    await next.start();
    expect(next.savedCount, 512);
    for (var i = 0; i < 640; i++) {
      final hit = next.lookup(player, _hash(i));
      expect(hit == null ? null : digest(hit), i < 128 ? null : _hash(i));
    }
    for (var page = 32; page < 160; page++) {
      final hints = next.known(player, group: 'Albums', page: page);
      expect(hints, hasLength(page == 32 || page == 159 ? 8 : 12));
      expect(hints.take(4), [for (var j = 0; j < 4; j++) _short(4 * page + j)]);
    }
    expect(next.known(other, group: 'Albums', page: 159), isEmpty);
    expect(next.lookup(other, _hash(639)), isNull);
    // Touch one retained cover offline. Adding another player's cover
    // should keep this one and never share either image across players.
    next.accept(player, _hash(128), '');
    _add(next, 640, scope: other);
    await next.settled;
    final last = CoverStore(() async => dir.path);
    await last.start();
    expect(last.savedCount, 512);
    expect(last.lookup(player, _hash(128)), variant(128));
    expect(last.lookup(player, _hash(640)), isNull);
    expect(last.lookup(other, _hash(640)), variant(640));
    await last.clear();
    expect(dir.listSync(), isEmpty);
  });

  test(
    'a full library also retains repeated playlist and search covers',
    () async {
      final c = CoverStore(() async => dir.path);
      await c.start();
      // 512 different pictures, 256 of them repeated on another list.
      String playlist(int n) =>
          CoverStore.slot('Playlists', {'position': n, 'rowKey': '3' * 32});
      for (int i = 0; i < CoverStore.imageLimit; i++) {
        _add(c, i);
        if (i.isOdd) c.accept(player, _hash(i), '', slot: playlist(i));
      }
      await c.settled;
      final reopened = CoverStore(() async => dir.path);
      await reopened.start();
      expect(reopened.savedCount, 512);
      expect(reopened.length, 768);
      expect(reopened.hasTemporary, isFalse);
      for (int i = 0; i < CoverStore.imageLimit; i++) {
        final bytes = reopened.lookup(player, _hash(i));
        expect(bytes, variant(i));
        if (i.isOdd) {
          expect(reopened.lookup(player, '', slot: playlist(i)), same(bytes));
        }
        expect(reopened.lookup(other, _hash(i)), isNull);
      }
      expect(reopened.known(player), hasLength(96));
      await reopened.clear();
      expect(reopened.known(player), isEmpty);
      expect(dir.listSync(), isEmpty);
    },
  );

  test('a single repeated album cannot evict an unrelated picture', () async {
    final c = store(limit: 2);
    _add(c, 1);
    for (int i = 2; i < 20; i++) {
      _add(c, 2, slot: _hash(i + 20));
    }
    await c.settled;
    expect(c.savedCount, 2);
    expect(c.length, 8);
    expect(dir.listSync(), hasLength(8));
    final reopened = store(limit: 2);
    await reopened.start();
    expect(reopened.lookup(player, _hash(1)), variant(1));
    expect(reopened.lookup(player, '', slot: _hash(32)), isNull);
    expect(reopened.lookup(player, '', slot: _hash(33)), variant(2));
    reopened.accept(player, _hash(1), '');
    _add(reopened, 7);
    await reopened.settled;
    expect(reopened.lookup(player, _hash(2)), isNull);
    expect(dir.listSync(), hasLength(2));
    expect(reopened.known(player), [_short(7), _short(1)]);
    expect(reopened.savedCount, 2);
  });

  test(
    'replacing a shared picture preserves the other rows and player',
    () async {
      final c = store(limit: 4);
      _add(c, 1, slot: _hash(50));
      _add(c, 1, slot: _hash(51));
      _add(c, 1, scope: other, slot: _hash(50));
      await c.settled;
      _add(c, 2, slot: _hash(50));
      await c.settled;
      final next = store(limit: 4);
      await next.start();
      expect(next.lookup(player, '', slot: _hash(50)), variant(2));
      expect(next.lookup(player, '', slot: _hash(51)), variant(1));
      expect(next.lookup(other, '', slot: _hash(50)), variant(1));
      expect(next.lookup(other, _hash(2)), isNull);
      _add(next, 2, slot: _hash(51));
      expect(next.lookup(player, _hash(1)), isNull);
      expect(next.lookup(other, _hash(1)), variant(1));
      await next.settled;
      expect(next.savedCount, 2);
      expect(dir.listSync(), hasLength(3));
    },
  );

  test(
    'more than 96 previews survive restart and the requested section has priority',
    () async {
      final c = store();
      await c.start();
      for (int i = 0; i < 6; ++i) {
        _add(c, i);
      }
      c.rememberPage(player, 'Playlists', 0, [_hash(0), _hash(1), _hash(0)]);
      c.rememberPage(player, 'Playlists', 1, [_hash(2)]);
      c.rememberPage(player, 'Playlists', 3, [_hash(3)]);
      c.rememberPage(player, 'Albums', 0, [_hash(4)]);
      c.rememberPage(player, 'b' * 64, 0, [_hash(5)]);
      // Make all six older than the default hint window on disk as well.
      await c.settled;
      for (final f in dir.listSync().whereType<File>()) {
        if (f.path.endsWith('.jpg')) {
          await f.setLastModified(DateTime.utc(2021));
        }
      }
      _fill(c);
      await c.settled;
      final persisted = await index.readAsString();
      for (final s in ['Playlists', 'Albums', player, _hash(0), 'b' * 64]) {
        expect(persisted, isNot(contains(s)));
      }
      final next = store();
      await next.start();
      expect(next.savedCount, 111);
      expect(next.known(player), isNot(contains(_short(0))));
      final hints = next.known(player, group: 'Playlists');
      expect(hints.toSet(), hasLength(3));
      expect(hints.take(3), [_short(0), _short(1), _short(2)]);
      expect(hints, isNot(contains(_short(3))));
      expect(hints, isNot(contains(_short(4))));
      expect(next.known(player, group: 'Playlists', page: 1).first, _short(2));
      expect(next.known(player, group: 'Albums').first, _short(4));
      expect(next.known(player, group: 'b' * 64).first, _short(5));
      expect(next.known(other, group: 'Playlists'), isEmpty);
      expect(next.lookup(player, _hash(0)), variant(0));
      expect(next.lookup(player, _short(0)), isNull);
      expect(next.lookup(other, _hash(0)), isNull);
    },
  );

  test(
    'deleted or invalid images cannot reappear via saved page metadata',
    () async {
      final c = store();
      _add(c, 1);
      _add(c, 2);
      _add(c, 3, scope: other);
      c.rememberPage(player, 'Artists', 0, [
        _hash(1),
        _hash(2),
        _hash(3),
        _hash(4),
      ]);
      _fill(c);
      await c.settled;
      for (final file in dir.listSync().whereType<File>()) {
        if (file.path.endsWith('${_hash(1)}.jpg')) await file.delete();
        if (file.path.endsWith('${_hash(2)}.jpg')) {
          await file.writeAsBytes(variant(12));
        }
      }
      final fresh = store();
      await fresh.start();
      final hints = fresh.known(player, group: 'Artists');
      expect(hints, hasLength(96));
      for (int i = 1; i <= 4; ++i) {
        expect(hints, isNot(contains(_short(i))));
        expect(fresh.lookup(player, _hash(i)), isNull);
      }
      expect(fresh.known(other), [_short(3)]);
      expect(fresh.savedCount, 106);
    },
  );

  test(
    'unrecognized groups, malformed keys and empty reads do not poison page hints',
    () async {
      final c = store();
      _add(c, 0);
      for (final name in ['../Albums', 'Downloaded', '', 'b' * 63]) {
        c.rememberPage(player, name, 0, [_hash(0)]);
      }
      for (final page in [-1, 10001]) {
        c.rememberPage(player, 'Albums', page, [_hash(0)]);
      }
      c.rememberPage(other, 'Albums', 0, [_hash(0)]);
      c.rememberPage(player, 'Albums', 0, [_short(0), _hash(7)]);
      await c.settled;
      expect(index.existsSync(), isFalse);
      c.rememberPage(player, 'Albums', 0, [_hash(0)]);
      c.rememberPage(player, 'Albums', 0, const []);
      _fill(c);
      await c.settled;
      expect(c.known(player, group: 'Albums').first, _short(0));
      expect(c.known(player, group: 'Albums', page: -1), c.known(player));
      expect(c.known(player, group: '../Albums'), c.known(player));
    },
  );

  test(
    'replacement, eviction and clear never advertise an old picture',
    () async {
      final c = store(limit: 102);
      final label = 'c' * 64;
      _add(c, 0, slot: label);
      c.rememberPage(player, 'Songs', 0, [_hash(0)]);
      _add(c, 1, slot: label);
      c.rememberPage(player, 'Songs', 0, [_hash(1)]);
      for (var n = 10; n <= 110; ++n) {
        _add(c, n);
      }
      expect(c.known(player, group: 'Songs').first, _short(1));
      _add(c, 111);
      expect(c.known(player, group: 'Songs'), isNot(contains(_short(1))));
      expect(c.lookup(player, '', slot: label), isNull);
      c.rememberPage(player, 'Artists', 1, [_hash(110)]);
      await c.clear();
      expect(c.known(player, group: 'Artists', page: 1), isEmpty);
      expect(dir.listSync(), isEmpty);
      final restored = store();
      await restored.start();
      expect(restored.savedCount, 0);
    },
  );

  test(
    'a slow restore respects a newer page and a clear before startup',
    () async {
      final initial = store();
      _add(initial, 1);
      initial.rememberPage(player, 'Albums', 0, [_hash(1)]);
      await initial.settled;
      final gate = Completer<String?>();
      final next = CoverStore(() => gate.future);
      _add(next, 2);
      next.rememberPage(player, 'Albums', 0, [_hash(2)]);
      _fill(next);
      gate.complete(dir.path);
      await next.settled;
      expect(next.known(player, group: 'Albums').first, _short(2));
      final finalStore = store();
      await finalStore.clear();
      expect(dir.listSync(), isEmpty);
      expect(finalStore.length, 0);
    },
  );

  test(
    'the hint index is bounded and damaged hints cannot discard pictures',
    () async {
      final c = store();
      _add(c, 1);
      for (var n = 0; n < 140; ++n) {
        c.rememberPage(player, 'Playlists', n, [_hash(1)]);
      }
      await c.settled;
      final groups = jsonDecode(await index.readAsString()) as Map;
      expect(groups, hasLength(128));
      for (final invalid in [
        '{',
        '[]',
        jsonEncode({
          groups.keys.first: [true],
        }),
        jsonEncode({
          groups.keys.first: [_short(7)],
        }),
        'x' * 205000,
      ]) {
        await index.writeAsString(invalid);
        final next = store();
        await next.start();
        expect(next.known(player, group: 'Playlists', page: 139), [_short(1)]);
        expect(next.savedCount, 1);
      }
    },
  );

  test(
    'compact hints need a verified current page in the same group',
    () async {
      final c = store();
      for (final n in [1, 2, 3, 4, 5, 6]) {
        _add(c, n);
      }
      c.rememberPage(player, 'Songs', 0, [_hash(1), _hash(2)]);
      c.rememberPage(player, 'Songs', 1, [_hash(2), _hash(3)]);
      c.rememberPage(player, 'Songs', 2, [_hash(4)]);
      c.rememberPage(player, 'Albums', 1, [_hash(5)]);
      await c.settled;
      expect(c.known(player, group: 'Songs'), [
        _short(1),
        _short(2),
        _short(3),
      ]);
      expect(c.known(player, group: 'Songs', page: 1), [
        _short(2),
        _short(3),
        _short(1),
        _short(4),
      ]);
      expect(c.known(player, group: 'Albums', page: 1), [_short(5)]);
      expect(c.known(player, group: 'Songs', page: 3), hasLength(6));
      expect(c.known(other, group: 'Albums', page: 1), isEmpty);
      expect(c.lookup(player, _hash(6)), variant(6));
    },
  );

  test(
    'three large overlapping page hints retain the requested page first',
    () async {
      final c = store();
      for (int i = 0; i < 121; i++) {
        _add(c, i);
      }
      for (int page = 0; page < 3; page++) {
        c.rememberPage(player, 'Songs', page, [
          for (int i = page * 40; i <= page * 40 + 40; i++) _hash(i),
        ]);
      }
      await c.settled;
      final result = c.known(player, group: 'Songs', page: 1);
      expect(result, hasLength(96));
      expect(result.toSet(), hasLength(96));
      expect(result.take(41), [for (int i = 40; i <= 80; i++) _short(i)]);
    },
  );

  test(
    'the old flat cache can learn from a key-only hit with hints blocked',
    () async {
      final initial = store();
      _add(initial, 1);
      await initial.settled;
      final blocked = await Directory(index.path).create();
      final loaded = store();
      await loaded.start();
      loaded.accept(player, _hash(1), '');
      loaded.rememberPage(player, 'Playlists', 0, [_hash(1)]);
      _fill(loaded);
      await loaded.settled;
      expect(loaded.savedCount, 106);
      expect(loaded.known(player, group: 'Playlists').first, _short(1));
      await blocked.delete();
      loaded.rememberPage(player, 'Playlists', 0, [_hash(1)]);
      await loaded.settled;
      expect(index.existsSync(), isTrue);
      final recovered = store();
      await recovered.start();
      expect(recovered.known(player, group: 'Playlists').first, _short(1));
      await loaded.clear();
      expect(dir.listSync(), isEmpty);
    },
  );

  test(
    'album hints keep an older header after the page index is lost',
    () async {
      final c = store();
      await c.start();
      final slot = '3' * 64;
      _add(c, 1, slot: slot);
      _add(c, 2, slot: c.detailSlot(player, slot, _hash(1)));
      _add(c, 3);
      _fill(c);
      expect(c.known(player, group: slot), isNot(contains(_short(2))));
      List<String> hints() => c.known(player, group: slot, albumTracks: true);
      expect(hints(), hasLength(8));
      expect(hints().first, _short(2));
      expect(c.known(other, group: slot, albumTracks: true), isEmpty);
      _add(c, 4, slot: slot);
      expect(hints(), isNot(contains(_short(2))));
      c.rememberPage(player, slot, 0, [_hash(3)]);
      expect(hints(), [_short(3)]);
      await c.settled;
    },
  );

  for (final section in ['Albums', 'Playlists']) {
    test(
      'only album tracks trim fallback hints on open and scroll from $section',
      () async {
        final b = _Bridge(dir);
        final r = Remote(b)..accept(apple(frame: frame(section: section)));
        addTearDown(r.dispose);
        await r.covers.start();
        _fill(r.covers);
        await r.enterTab(1);
        final row = r.libraryRows.first;
        await r.activateRow(r.listIdentity!, 0, row);
        final count = section == 'Albums' ? 8 : 96;
        expect(b.calls.last.$2['parent'], row['id']);
        expect(b.calls.last.$2['knownCovers'], hasLength(count));
        final items = frame(section: '', revision: 'opened', end: false)
          ..['requestedParent'] = row['id']
          ..['albumTracks'] = section == 'Albums';
        r.accept(apple(frame: items));
        r.userScrolled(1);
        final read = r.extendLibrary();
        final next = b.calls.last.$2;
        expect(next['parent'], 'ui:opened:scroll');
        expect(next['page'], 1);
        expect(next['knownCovers'], hasLength(count));
        final more =
            assisted('next', 1, [5, 6, 7], from: next['parent'], end: true)
              ..['appleLayout'] = 'tracks'
              ..['albumTracks'] = section == 'Albums'
              ..['title'] = items['title'];
        r.accept(apple(frame: more));
        await read;
        expect(r.libraryRows.last['title'], 'Track 7');
        await r.openSection('Albums');
        expect(b.calls.last.$2['section'], 'Albums');
        expect(b.calls.last.$2['knownCovers'], hasLength(96));
        await r.covers.settled;
      },
    );
  }

  test(
    'Remote prefers the requested page after restarting and retains the wire limit',
    () async {
      final first = Remote(_Bridge(dir));
      addTearDown(first.dispose);
      first.accept(apple(frame: batchPage(0, image: true)));
      await first.enterTab(1);
      first.userScrolled(1);
      final read = first.extendLibrary();
      first.accept(apple(frame: batchPage(1, image: true)));
      await read;
      await first.covers.settled;
      for (final f in dir.listSync().whereType<File>()) {
        if (f.path.endsWith('.jpg')) {
          await f.setLastModified(DateTime.utc(2021));
        }
      }
      _fill(first.covers);
      await first.covers.settled;
      final b = _Bridge(dir);
      final next = Remote(b)..accept(apple());
      addTearDown(next.dispose);
      await next.covers.start();
      await next.enterTab(1);
      final args = b.calls.single.$2;
      expect(args.keys, unorderedEquals(['section', 'knownCovers']));
      expect(args['section'], 'Playlists');
      expect(args['knownCovers'], hasLength(2));
      expect(args['knownCovers'].take(2), [_short(0), _short(1)]);
      final top = batchPage(0);
      top['items'][0]['thumbKey'] = _hash(0);
      next.accept(apple(frame: top));
      expect(next.thumbnail(next.libraryRows.first), variant(0));
      next.userScrolled(1);
      final pending = next.extendLibrary();
      final follow = b.calls.last.$2;
      expect(follow['parent'], 'ui:p0:scroll');
      expect(follow['page'], 1);
      expect(follow['knownCovers'].first, _short(1));
      next.accept(apple(frame: batchPage(1)));
      await pending;
      expect(next.thumbnail(next.libraryRows[12]), variant(1));
      expect(b.calls.map((v) => v.$1), ['browse', 'browse']);
      await next.clearCovers();
      expect(dir.listSync(), isEmpty);
    },
  );

  test(
    'playlist and album hints follow only the selected folder, without using stale controls',
    () async {
      final b = _Bridge(dir);
      final r = Remote(b)..accept(apple(frame: frame()));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      final tracks = frame(section: '', revision: 'detail')
        ..['requestedParent'] = b.calls.last.$2['parent']
        ..['thumbKey'] = _hash(1)
        ..['thumb'] = base64Encode(variant(1));
      tracks['items'][0]['thumbKey'] = _hash(2);
      tracks['items'][0]['thumb'] = base64Encode(variant(2));
      r.accept(apple(frame: tracks));
      _fill(r.covers);
      await r.covers.settled;
      expect(r.covers.known(player), isNot(contains(_short(1))));
      await r.openSection('Playlists');
      r.accept(apple(frame: frame(revision: 'new')));
      await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      expect(b.calls.last.$2['knownCovers'].take(2), [_short(1), _short(2)]);
      expect(b.calls.last.$2['parent'], 'ui:new:0');
      r.accept(
        apple(
          frame: frame(section: '', revision: 'again'),
        ),
      );
      await r.openSection('Albums');
      r.accept(
        apple(
          frame: frame(revision: 'albums', section: 'Albums'),
        ),
      );
      await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      expect(b.calls.last.$2['knownCovers'], isNot(contains(_short(1))));
      expect(b.calls.last.$2['parent'], 'ui:albums:0');
    },
  );
}
