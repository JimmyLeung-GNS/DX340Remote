import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'lyrics.dart';

/// Offline copies come from a file the user chose or an explicit save.
/// Player-panel text stays in memory. File names are exact song fingerprints.
class SavedLyrics {
  const SavedLyrics(this.document, this.source, {this.offsetMs = 0});
  final LyricDocument document;
  final String source;
  final int offsetMs;
}

class LyricStore {
  LyricStore(this.directory);
  final Future<String?> Function() directory;
  static const limit = 200;
  static const _maxFile = 256 * 1024;
  static final _key = RegExp(r'^[0-9a-f]{64}$');
  static final _name = RegExp(r'^[0-9a-f]{64}\.json$');
  static final _source = RegExp(r'^(import|lrclib:[1-9][0-9]{0,18})$');
  Future<void> _tail = Future.value();
  Future<T> _run<T>(T fallback, Future<T> Function(Directory) work) {
    final result = _tail.then((_) async {
      try {
        final path = await directory();
        if (path == null || path.isEmpty) return fallback;
        final dir = Directory(path);
        if (!dir.isAbsolute) return fallback;
        if (!await dir.exists()) await dir.create(recursive: true);
        if (await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.directory) {
          return fallback;
        }
        return await work(dir);
      } catch (_) {
        return fallback;
      }
    });
    _tail = result.then<void>((_) {});
    return result;
  }

  File _path(Directory dir, String name) => File.fromUri(dir.uri.resolve(name));
  Stream<File> _files(Directory dir) => dir
      .list(followLinks: false)
      .where((f) => f is File && _name.hasMatch(f.uri.pathSegments.last))
      .cast<File>();

  Future<int> count() => _run(-1, (dir) => _files(dir).length);

  // Apple Music on the DX340 sometimes drops the fractional second after a
  // restart. Keep the stored identities intact. Try the other representation
  // only for a fully identified album track, never two nearby precise lengths.
  Future<String?> roundedAppleKey(
    SongQuery song,
    String player,
    String source,
  ) async {
    if (source != 'com.apple.android.music' ||
        song.album.trim().isEmpty ||
        song.durationMs < 1000 ||
        song.storageKey(player, source) == null) {
      return null;
    }
    final keys = await _run(<String>{}, (dir) async {
      final files = <String>{};
      await for (final file in _files(dir)) {
        if (files.length >= limit) return <String>{};
        files.add(file.uri.pathSegments.last.substring(0, 64));
      }
      return files;
    });
    if (keys.isEmpty || keys.contains(song.storageKey(player, source))) {
      return null;
    }
    if (song.durationMs % 1000 != 0 &&
        !keys.contains(
          SongQuery(
            song.title,
            song.artist,
            song.album,
            song.durationMs ~/ 1000 * 1000,
          ).storageKey(player, source),
        )) {
      return null;
    }
    return _compareOffThread(keys, song, player, source);
  }

  static Future<String?> _compareOffThread(
    Set<String> keys,
    SongQuery song,
    String player,
    String source,
  ) async {
    // Compare bounded fingerprints off the UI thread. Never probe hundreds
    // of filesystem paths, persist tags or rename a user's existing copy.
    try {
      return await Isolate.run(
        () => _matchingAppleKey(keys, song, player, source),
      );
    } on Exception {
      return null;
    }
  }

  static String? _matchingAppleKey(
    Set<String> keys,
    SongQuery song,
    String player,
    String source,
  ) {
    final start = song.durationMs ~/ 1000 * 1000;
    String? match;
    for (var delta = 0; delta < 1000; delta++) {
      final candidate = SongQuery(
        song.title,
        song.artist,
        song.album,
        start + delta,
      ).storageKey(player, source);
      if (candidate == null || !keys.contains(candidate)) continue;
      if (match != null || (delta != 0 && song.durationMs != start)) {
        return null;
      }
      match = candidate;
    }
    return match;
  }

  Future<SavedLyrics?> read(String key) =>
      _run<SavedLyrics?>(null, (dir) async {
        if (!_key.hasMatch(key)) return null;
        final f = _path(dir, '$key.json');
        if (await FileSystemEntity.type(f.path, followLinks: false) !=
                FileSystemEntityType.file ||
            await f.length() > _maxFile) {
          return null;
        }
        final data = jsonDecode(await f.readAsString());
        if (data is! Map ||
            data['key'] != key ||
            data['version'] != 1 ||
            data['source'] is! String ||
            !_source.hasMatch(data['source']) ||
            data['offset'] is! int ||
            (data['offset'] as int).abs() > 15000) {
          return null;
        }
        final digest = sha256.convert(
          utf8.encode(
            jsonEncode([key, data['source'], data['offset'], data['lines']]),
          ),
        );
        if (digest.toString() != data['digest']) return null;
        final doc = LyricDocument.decode(data['lines']);
        return doc == null
            ? null
            : SavedLyrics(doc, data['source'], offsetMs: data['offset']);
      });

  Future<bool> save(String key, SavedLyrics data) =>
      _write(key, data, replace: true);

  /// Check inside the same serialized operation as the write. A choice in
  /// Find in Music must never silently replace an earlier offline copy.
  Future<bool> saveIfAbsent(String key, SavedLyrics data) =>
      _write(key, data, replace: false);

  Future<bool> _write(String key, SavedLyrics data, {required bool replace}) =>
      _run(false, (dir) async {
        if (!_key.hasMatch(key) ||
            !_source.hasMatch(data.source) ||
            data.offsetMs.abs() > 15000) {
          return false;
        }
        final file = _path(dir, '$key.json');
        final exists = await FileSystemEntity.type(
          file.path,
          followLinks: false,
        );
        if (!replace && exists != FileSystemEntityType.notFound) return false;
        if (exists != FileSystemEntityType.file &&
            (exists != FileSystemEntityType.notFound ||
                await _files(dir).length >= limit)) {
          return false;
        }
        final lines = data.document.toList();
        final digest = sha256.convert(
          utf8.encode(jsonEncode([key, data.source, data.offsetMs, lines])),
        );
        final bytes = utf8.encode(
          jsonEncode({
            'version': 1,
            'key': key,
            'lines': lines,
            'source': data.source,
            'offset': data.offsetMs,
            'digest': digest.toString(),
          }),
        );
        if (bytes.length > _maxFile) return false;
        final temp = _path(dir, '$key.tmp');
        if (await FileSystemEntity.type(temp.path, followLinks: false) ==
            FileSystemEntityType.link) {
          return false;
        }
        try {
          await temp.writeAsBytes(bytes, flush: true);
          await temp.rename(file.path);
          return true;
        } finally {
          if (await temp.exists()) await temp.delete();
        }
      });

  Future<bool> remove(String key) => _run(false, (dir) async {
    if (!_key.hasMatch(key)) return false;
    final file = _path(dir, '$key.json');
    if (await file.exists()) await file.delete();
    return true;
  });

  Future<bool> clear() => _run(false, (dir) async {
    await for (final file in _files(dir)) {
      await file.delete();
    }
    return true;
  });
}
