import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dx340_phone/cover_store.dart';
import 'package:flutter_test/flutter_test.dart';

// An 8 x 8 synthetic test pattern, never a user's cover.
const encoded =
    '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAAIAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD8q3dpGLMSzE5JJySaKKKbbk227tgf/9k=';
final jpg = base64Decode(encoded);
String digest(List<int> bytes) => sha256.convert(bytes).toString();
final hash = digest(jpg);
final player = '1' * 32;
final other = '2' * 32;
final row = {'position': 5, 'rowKey': '3' * 32};
final slot = CoverStore.slot('Playlists', row);
Uint8List variant(int index) => Uint8List.fromList([
  0xff,
  0xd8,
  0xff,
  0xfe,
  0,
  4,
  index >> 8,
  index & 255,
  ...jpg.skip(2),
]);

void main() {
  late Directory dir;
  CoverStore store({int limit = 512}) =>
      CoverStore(() async => dir.path, limit: limit);
  setUp(
    () async => dir = await Directory.systemTemp.createTemp('dx340-cover-test'),
  );
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test(
    'restart, key-only reference and no cross-player cache disclosure',
    () async {
      final first = store();
      first.accept(player, hash, encoded, slot: slot);
      await first.settled;
      expect(first.length, 1);
      final restored = store();
      await restored.start();
      expect(restored.lookup(player, hash), jpg);
      expect(restored.lookup(player, '', slot: slot), jpg);
      expect(restored.lookup(other, hash), isNull);
      expect(restored.known(other), isEmpty);
      expect(restored.known(player), [hash.substring(0, 16)]);
      expect(restored.lookup(player, '0' * 64, slot: slot), isNull);
      restored.accept(other, hash, '', slot: slot);
      expect(restored.lookup(other, '', slot: slot), isNull);
      restored.accept(player, hash, '', slot: 'c' * 64);
      expect(restored.lookup(player, '', slot: 'c' * 64), jpg);
      await restored.settled;
      expect(restored.known(player), hasLength(1));
      expect(restored.length, 2);
      expect(restored.savedCount, 1);
      expect(restored.hasTemporary, isFalse);
    },
  );

  test(
    'the first upgrade keeps verified rows, headers and page hints offline',
    () async {
      final cache = Directory.fromUri(dir.uri.resolve('old/'));
      final old = CoverStore(() async => cache.path);
      final header = variant(51);
      final key = digest(header);
      final detail = old.detailSlot(player, slot, hash);
      old.accept(player, hash, encoded, slot: slot);
      old.accept(player, key, base64Encode(header), slot: detail);
      old.rememberPage(player, 'Albums', 2, [key]);
      await old.settled;
      final otherFile = File.fromUri(cache.uri.resolve('other.jpg'));
      await otherFile.writeAsString('unrelated');
      final now = CoverStore(
        () async => dir.path,
        previousDirectory: () async => cache.path,
      );
      await now.start();
      expect(now.savedCount, 2);
      expect(now.lookup(player, '', slot: slot), jpg);
      expect(now.lookup(other, '', slot: slot), isNull);
      expect(now.lookup(player, '', slot: detail), header);
      expect(
        now.known(player, group: 'Albums', page: 2).first,
        key.substring(0, 16),
      );
      expect(cache.listSync().single.path, otherFile.path);
      final again = store();
      await again.start();
      expect(again.lookup(player, '', slot: slot), jpg);
      expect(again.lookup(player, '', slot: detail), header);
      expect(again.savedCount, 2);
      await now.clear();
      expect(await otherFile.readAsString(), 'unrelated');
      expect(dir.listSync().whereType<File>(), isEmpty);
    },
  );

  test(
    'an interrupted upgrade cannot overwrite newer covers or promote corruption',
    () async {
      final cache = Directory.fromUri(dir.uri.resolve('old/'));
      final old = CoverStore(() async => cache.path);
      old.accept(player, hash, encoded, slot: slot);
      await old.settled;
      final corrupt = File.fromUri(cache.uri.resolve('$other-$slot-$hash.jpg'));
      await corrupt.writeAsString('bad');
      final fresh = store();
      final replacement = variant(65);
      fresh.accept(
        player,
        digest(replacement),
        base64Encode(replacement),
        slot: slot,
      );
      await fresh.settled;
      final update = CoverStore(
        () async => dir.path,
        previousDirectory: () async => cache.path,
      );
      await update.start();
      expect(update.savedCount, 1);
      expect(update.lookup(player, '', slot: slot), replacement);
      expect(update.lookup(other, '', slot: slot), isNull);
      expect(cache.listSync(), isEmpty);
      final unavailable = CoverStore(
        () async => dir.path,
        previousDirectory: () async =>
            throw const FileSystemException('locked'),
      );
      await unavailable.start();
      expect(unavailable.savedCount, 1);
    },
  );

  test(
    'clearing during upgrade cannot restore old previews on restart',
    () async {
      final cache = Directory.fromUri(dir.uri.resolve('old/'));
      final old = CoverStore(() async => cache.path);
      old.accept(player, hash, encoded, slot: slot);
      old.rememberPage(player, 'Songs', 0, [hash]);
      await old.settled;
      final gate = Completer<String?>();
      final upgrade = CoverStore(
        () async => dir.path,
        previousDirectory: () => gate.future,
      );
      final read = upgrade.start();
      final clear = upgrade.clear();
      gate.complete(cache.path);
      await Future.wait([read, clear]);
      final restored = CoverStore(
        () async => dir.path,
        previousDirectory: () async => cache.path,
      );
      await restored.start();
      expect(restored.savedCount, 0);
      expect(restored.lookup(player, '', slot: slot), isNull);
      expect(cache.listSync(), isEmpty);
      expect(dir.listSync().whereType<File>(), isEmpty);
    },
  );

  test('offline header and list survive restart independently', () async {
    final original = store();
    final header = variant(103);
    final headerHash = digest(header);
    original.accept(player, hash, encoded, slot: slot);
    final detail = original.detailSlot(player, slot, hash);
    original.accept(player, headerHash, base64Encode(header), slot: detail);
    original.accept(player, hash, '', slot: slot);
    await original.settled;
    final restored = store();
    await restored.start();
    expect(restored.length, 2);
    expect(restored.savedCount, 2);
    expect(restored.detailSlot(player, slot, ''), detail);
    expect(restored.lookup(player, '', slot: detail), header);
    expect(restored.lookup(player, '', slot: slot), jpg);
    expect(restored.lookup(other, '', slot: detail), isNull);
    expect(restored.detailSlot(player, '', hash), '');
    expect(restored.detailSlot(player, slot, 'broken'), '');
    expect(restored.detailSlot(player, slot, headerHash), isNot(detail));
    await restored.clear();
    expect(await dir.list().isEmpty, true);
  });

  test('fallback needs exact source row, section and position', () {
    expect(slot, hasLength(64));
    expect(CoverStore.slot('Albums', row), isNot(slot));
    expect(CoverStore.slot('Playlists', {...row, 'position': 6}), isNot(slot));
    expect(
      CoverStore.slot('Playlists', {...row, 'rowKey': '5' * 32}),
      isNot(slot),
    );
    for (final bad in [
      {...row, 'position': null},
      {...row, 'position': -1},
      {...row, 'rowKey': '../unsafe'},
    ]) {
      expect(CoverStore.slot('Playlists', bad), '');
    }
    expect(CoverStore.slot('', row), '');
  });

  test(
    'bad base64, invalid hash, oversized JPEG or dimension and traversal rejected',
    () async {
      final c = store();
      final large = Uint8List.fromList(jpg);
      final sof = List.generate(
        jpg.length - 1,
        (i) => i,
      ).firstWhere((i) => jpg[i] == 255 && jpg[i + 1] == 192);
      large[sof + 5] = 128;
      for (final b in [
        large,
        Uint8List(5000),
        Uint8List.fromList([255, 216, 255, 217]),
        Uint8List.fromList([...jpg.take(10), 255, 217]),
      ]) {
        c.accept(player, digest(b), base64Encode(b));
      }
      c.accept(player, '0' * 64, encoded);
      c.accept(player, hash, '?!/@');
      c.accept(player, '../x', encoded);
      c.accept('../player', hash, encoded);
      c.accept(player, hash, 'a' * 5501);
      await c.settled;
      expect(c.length, 0);
      expect(dir.listSync(), isEmpty);
    },
  );

  test(
    'replaces covers, evicts old rows, ignores unrelated files, removes tampered data',
    () async {
      final c = store(limit: 2);
      c.accept(player, hash, encoded, slot: slot);
      await c.settled;
      for (final i in [1, 2, 3]) {
        final b = variant(i);
        c.accept(player, digest(b), base64Encode(b), slot: i == 1 ? slot : '');
      }
      await c.settled;
      expect(c.length, 2);
      expect(c.savedCount, 2);
      expect(dir.listSync().length, 2);
      expect(c.lookup(player, '', slot: slot), isNull);
      final unrelated = File.fromUri(dir.uri.resolve('readme.jpg'));
      await unrelated.writeAsString('test');
      final suspect = dir.listSync().whereType<File>().firstWhere(
        (f) => f.path.endsWith('${digest(variant(2))}.jpg'),
      );
      await suspect.writeAsBytes(jpg);
      final after = store();
      await after.start();
      expect(after.length, 1);
      expect(await suspect.exists(), false);
      expect(after.lookup(player, digest(variant(3))), variant(3));
      await after.clear();
      expect(await unrelated.readAsString(), 'test');
      expect(dir.listSync(), hasLength(1));
    },
  );

  test(
    'clear before restore, in-flight writes and fresh data take precedence',
    () async {
      final c = store();
      c.accept(player, hash, encoded);
      await c.settled;
      final gate = Completer<String?>();
      final delayed = CoverStore(() => gate.future);
      final clear = delayed.clear();
      final b = variant(10);
      delayed.accept(player, digest(b), base64Encode(b));
      gate.complete(dir.path);
      await clear;
      await delayed.settled;
      expect(delayed.length, 1);
      final check = store();
      await check.start();
      expect(check.lookup(player, hash), isNull);
      expect(check.lookup(player, digest(b)), b);
      check.accept(player, hash, encoded);
      await check.clear();
      expect(dir.listSync(), isEmpty);
      expect(check.length, 0);
      expect(check.savedCount, 0);
    },
  );

  test(
    'restoration cannot overwrite a newly received slot or outrank it',
    () async {
      final first = store();
      first.accept(player, hash, encoded, slot: slot);
      final b = variant(3);
      first.accept(player, digest(b), base64Encode(b));
      await first.settled;
      final after = store(limit: 2);
      final read = after.start();
      final fresh = variant(22);
      after.accept(player, digest(fresh), base64Encode(fresh), slot: slot);
      await read;
      await after.settled;
      expect(after.known(player).first, digest(fresh).substring(0, 16));
      expect(after.lookup(player, '', slot: slot), fresh);
      expect(dir.listSync().length, 2);
      expect(after.lookup(player, hash), isNull);
    },
  );

  test('saved count excludes writes waiting for the cache directory', () async {
    final gate = Completer<String?>();
    final c = CoverStore(() => gate.future);
    c.accept(player, hash, encoded, slot: slot);
    expect(c.savedCount, 0);
    gate.complete(dir.path);
    await c.settled;
    expect(c.savedCount, 1);
    final replacement = variant(76);
    c.accept(
      player,
      digest(replacement),
      base64Encode(replacement),
      slot: slot,
    );
    expect(c.savedCount, 0);
    await c.settled;
    expect(c.savedCount, 1);
    expect(c.hasTemporary, isFalse);
    await c.clear();
    expect(c.savedCount, 0);
  });

  test(
    'a reference saves a temporary preview after storage recovers',
    () async {
      var available = false;
      final c = CoverStore(() async => available ? dir.path : null);
      c.accept(player, hash, encoded, slot: slot);
      await c.settled;
      expect(c.hasTemporary, isTrue);
      expect(c.savedCount, 0);
      available = true;
      c.accept(player, hash, '', slot: slot);
      await c.settled;
      expect(c.savedCount, 1);
      expect(c.hasTemporary, isFalse);
      final reread = store();
      await reread.start();
      expect(reread.lookup(player, '', slot: slot), jpg);
    },
  );

  test('a failed file write recovers on a later matching hash', () async {
    final c = store();
    await c.start();
    final blocked = Directory.fromUri(
      dir.uri.resolve('$player-$slot-$hash.jpg'),
    );
    await blocked.create();
    c.accept(player, hash, encoded, slot: slot);
    await c.settled;
    expect(c.hasTemporary, isTrue);
    expect(c.lookup(player, hash), jpg);
    await blocked.delete();
    c.accept(player, hash, '', slot: slot);
    await c.settled;
    expect(c.savedCount, 1);
    final after = store();
    await after.start();
    expect(after.lookup(player, hash), jpg);
  });

  test(
    'eviction while open changes the count without losing usable images',
    () async {
      final c = store();
      final second = variant(86);
      c.accept(player, hash, encoded, slot: slot);
      c.accept(player, digest(second), base64Encode(second));
      await c.settled;
      expect(c.savedCount, 2);
      await File.fromUri(dir.uri.resolve('$player-$slot-$hash.jpg')).delete();
      await c.checkSaved();
      expect(c.savedCount, 1);
      expect(c.hasTemporary, isTrue);
      expect(c.lookup(player, hash), jpg);
      expect(c.lookup(other, hash), isNull);
      c.accept(player, hash, '', slot: slot);
      await c.settled;
      expect(c.savedCount, 2);
      await dir.delete(recursive: true);
      await c.checkSaved();
      expect(c.savedCount, 0);
      expect(c.hasTemporary, isTrue);
      c.accept(player, hash, '', slot: slot);
      await c.settled;
      expect(c.savedCount, 1);
      final after = store();
      await after.start();
      expect(after.lookup(player, hash), jpg);
      expect(after.lookup(player, digest(second)), isNull);
    },
  );

  test(
    'a corrupt file of the same size is excluded and repaired locally',
    () async {
      final c = store();
      c.accept(player, hash, encoded);
      await c.settled;
      final file = dir.listSync().single as File;
      final damaged = Uint8List.fromList(jpg)..[20] ^= 1;
      await file.writeAsBytes(damaged);
      await c.checkSaved();
      expect(c.savedCount, 0);
      expect(c.lookup(player, hash), jpg);
      c.accept(player, hash, '');
      await c.settled;
      expect(c.savedCount, 1);
      expect(await file.readAsBytes(), jpg);
    },
  );

  test('eviction followed by a clear needs no replacement files', () async {
    final c = CoverStore(() async => dir.uri.resolve('cache').toFilePath());
    c.accept(player, hash, encoded);
    await c.settled;
    expect(c.savedCount, 1);
    await Directory.fromUri(dir.uri.resolve('cache')).delete(recursive: true);
    await c.clear();
    expect(c.savedCount, 0);
    expect(c.length, 0);
    expect(dir.listSync(), isEmpty);
  });

  test('a clear retires retries and a concurrent count check', () async {
    final c = store();
    c.accept(player, hash, encoded, slot: slot);
    await c.settled;
    final pending = c.checkSaved();
    final next = variant(74);
    c.accept(player, digest(next), base64Encode(next), slot: slot);
    await c.clear();
    await pending;
    expect(c.length, 0);
    expect(c.savedCount, 0);
    expect(dir.listSync(), isEmpty);
    final restored = store();
    await restored.start();
    expect(restored.length, 0);
  });

  test('native storage failure degrades to a bounded memory cache', () async {
    final c = CoverStore(
      () async => throw const FileSystemException(),
      limit: 103,
    );
    for (int i = 0; i < 112; i++) {
      final b = variant(i);
      c.accept(player, digest(b), base64Encode(b));
    }
    await c.settled;
    expect(c.length, 103);
    expect(c.savedCount, 0);
    expect(c.hasTemporary, isTrue);
    expect(c.known(player).length, 96);
    expect(c.lookup(player, digest(variant(111))), variant(111));
    expect(c.lookup(player, digest(variant(8))), isNull);
    await c.clear();
    expect(c.length, 0);
  });
}
