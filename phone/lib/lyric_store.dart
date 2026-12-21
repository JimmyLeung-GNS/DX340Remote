import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'lyrics.dart';

/// Only an explicitly saved import or chosen LRCLIB result may reach this store.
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

  Future<bool> save(String key, SavedLyrics data) => _run(false, (dir) async {
    if (!_key.hasMatch(key) ||
        !_source.hasMatch(data.source) ||
        data.offsetMs.abs() > 15000) {
      return false;
    }
    final file = _path(dir, '$key.json');
    final exists = await FileSystemEntity.type(file.path, followLinks: false);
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
