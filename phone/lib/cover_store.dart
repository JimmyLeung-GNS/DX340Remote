import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// Only small, verified JPEGs. The cache contains no titles, commands, URIs,
/// raw Bluetooth identifiers, directory paths or transcripts. Native bridges
/// provide private storage excluded from backup and the old purgeable cache.
class CoverStore {
  CoverStore(this.directory, {this.previousDirectory, this.limit = imageLimit})
    : assert(limit > 0);
  static const imageLimit = 512;
  final Future<String?> Function() directory;
  final Future<String?> Function()? previousDirectory;
  final int limit;
  // A filtered result, All songs and multiple playlists can show one JPEG.
  // Bound the distinct scoped images and the row files separately. Keeping
  // the old file format preserves existing previews and isolates corruption.
  int get _rowLimit => limit * 4;
  static final _scope = RegExp(r'^[a-f0-9]{32}$');
  static final _hash = RegExp(r'^[a-f0-9]{64}$');
  static final _name = RegExp(
    r'^([a-f0-9]{32}-[a-f0-9]{64})-([a-f0-9]{64})\.jpg$',
  );
  static final _legacy = RegExp(r'^[a-f0-9]{64}\.jpg$');
  final _items = <String, ({String hash, Uint8List bytes})>{};
  final _images = <(String, String), Set<String>>{};
  Directory? _disk;
  Future<void>? _started;
  Future<void> _writes = Future.value();
  int _generation = 0;
  int get length => _items.length;

  // Count distinct JPEGs, not rows. A thumbnail and a larger detail preview
  // can differ, and a failed write only leaves the image in this process.
  final _onDisk = <String>{};
  int get savedCount => _onDisk.map((id) => _items[id]!.hash).toSet().length;
  bool get hasTemporary => _onDisk.length < _items.length;

  // Only called with a checked scope-slot ID. Recency follows verified
  // source references, never widget rebuilds or speculative cache lookups.
  void _put(String id, String key, Uint8List bytes) {
    final scope = id.substring(0, 32);
    final prior = _items.remove(id);
    if (prior != null && prior.hash != key) {
      _unlink(id, prior.hash);
    }
    final rows = _images.remove((scope, key)) ?? <String>{};
    rows.remove(id);
    if (rows.isNotEmpty) bytes = _items[rows.first]!.bytes;
    rows.add(id);
    _images[(scope, key)] = rows;
    _items[id] = (hash: key, bytes: bytes);
  }

  void _unlink(String id, String key) {
    final image = (id.substring(0, 32), key);
    final rows = _images[image]!..remove(id);
    if (rows.isEmpty) _images.remove(image);
    _onDisk.remove(id);
  }

  List<(String, String)> _trim() {
    final stale = <(String, String)>[];
    void remove(String id) {
      final key = _items.remove(id)!.hash;
      _unlink(id, key);
      stale.add((id, key));
    }

    while (_images.length > limit) {
      for (final id in _images.values.first.toList()) {
        remove(id);
      }
    }
    // Repeated references must never displace an unrelated, unique image.
    while (_items.length > _rowLimit) {
      remove(
        _items.keys.firstWhere(
          (id) => _images[(id.substring(0, 32), _items[id]!.hash)]!.length > 1,
        ),
      );
    }
    return stale;
  }

  // Use only identities from the same installed player and top-level section.
  // A changed position or a different full source label misses on purpose.
  static String slot(String section, Map<String, dynamic> row) {
    final key = row['rowKey'];
    final p = row['position'];
    if (!const {'Playlists', 'Artists', 'Albums', 'Songs'}.contains(section) ||
        key is! String ||
        !_scope.hasMatch(key) ||
        p is! int ||
        p < 0) {
      return '';
    }
    return sha256.convert(utf8.encode('$section:$p:$key')).toString();
  }

  // A song in one playlist cannot lend an image to a same-named song in
  // another playlist. Without a position the live image hash still works.
  static String playlistTrackSlot(String playlist, Map<String, dynamic> row) {
    if (!_hash.hasMatch(playlist) ||
        row['playable'] != true ||
        row['browsable'] != false) {
      return '';
    }
    final song = slot('Songs', row);
    if (song.isEmpty) return '';
    return sha256.convert(utf8.encode('playlist:$playlist:$song')).toString();
  }

  // A list thumbnail and the larger header are encoded differently. Keep
  // both so that scrolling the list again doesn't evict the detail image.
  // A changed list image must not inherit an old header, even at the same
  // position with the same title. Empty keys are common on clipped rows.
  String detailSlot(String scope, String slot, String thumbnailKey) {
    if (!_scope.hasMatch(scope) || !_hash.hasMatch(slot)) return '';
    final key = thumbnailKey.isEmpty
        ? _items['$scope-$slot']?.hash ?? ''
        : thumbnailKey;
    if (key.isNotEmpty && !_hash.hasMatch(key)) return '';
    return sha256.convert(utf8.encode('detail:$slot:$key')).toString();
  }

  Uint8List? lookup(String scope, String key, {String slot = ''}) {
    if (!_scope.hasMatch(scope)) return null;
    if (key.isEmpty) {
      return _hash.hasMatch(slot) ? _items['$scope-$slot']?.bytes : null;
    }
    if (!_hash.hasMatch(key)) return null;
    final rows = _images[(scope, key)];
    return rows == null ? null : _items[rows.first]!.bytes;
  }

  // A phone holds more images than it can name in one request. A page hint
  // selects only images already verified for this player. It
  // cannot supply bytes, identify a row for display or authorize a tap.
  final _pages = <String, List<String>>{};
  int _pageRevision = 0;
  int _savedPageRevision = 0;
  static const _maxPages = 128;
  static const _maxPageImages = 51; // A header and at most 50 rows.
  static const _maxHintsBytes = 200 * 1024;
  static final _prefix = RegExp(r'^[0-9a-f]{16}$');

  static String _pageKey(String scope, String group, int page) {
    if (!_scope.hasMatch(scope) ||
        page < 0 ||
        page > 10000 ||
        !(_hash.hasMatch(group) ||
            const {
              'Playlists',
              'Artists',
              'Albums',
              'Songs',
            }.contains(group))) {
      return '';
    }
    return sha256.convert(utf8.encode('page:$scope:$group:$page')).toString();
  }

  List<String> known(
    String scope, {
    String group = '',
    int page = 0,
    bool albumTracks = false,
  }) {
    if (!_scope.hasMatch(scope)) return [];
    final available = _images.keys
        .toList()
        .reversed
        .where((e) => e.$1 == scope)
        .map((e) => e.$2.substring(0, 16))
        .toSet();
    // Numbered album pages usually have one header or no pictures. Keep
    // its saved detail ahead of unrelated covers even after index eviction.
    // A missing hint only costs a fresh preview, never a row or a command.
    final limit = albumTracks ? 8 : 96;
    final detail = albumTracks ? detailSlot(scope, group, '') : '';
    final header = detail.isEmpty ? null : _items['$scope-$detail']?.hash;
    if (page < 0 || page > 10000) return available.take(limit).toList();
    // Repeated reads need only the requested viewport and its neighbours.
    // Padding each hit to 96 used several more Bluetooth writes per page.
    // Keep the recent fallback for unseen pages or missing local images.
    final current = _pages[_pageKey(scope, group, page)];
    final preferred = <String>{
      if (header != null) header.substring(0, 16),
      ...?current?.where(available.contains),
      for (final n in [page - 1, page + 1])
        ...?_pages[_pageKey(scope, group, n)]?.where(available.contains),
    };
    if (current == null ||
        current.isEmpty ||
        !current.every(available.contains)) {
      preferred.addAll(available.take(limit));
    }
    return preferred.take(limit).toList();
  }

  void rememberPage(
    String scope,
    String group,
    int page,
    Iterable<String> keys,
  ) {
    final id = _pageKey(scope, group, page);
    if (id.isEmpty) return;
    final hits = <String>{
      for (final key in keys.take(_maxPageImages))
        if (_hash.hasMatch(key) && lookup(scope, key) != null)
          key.substring(0, 16),
    };
    if (hits.isEmpty) return;
    final old = _pages.remove(id);
    _pages[id] = hits.toList();
    if (_pages.length > _maxPages) _pages.remove(_pages.keys.first);
    if (old == null || hits.length != old.length || !hits.containsAll(old)) {
      _pageRevision++;
    }
    if (_savedPageRevision == _pageRevision) return;
    final generation = _generation;
    final ready = start();
    _writes = _writes.then((_) async {
      await ready;
      final dir = _disk;
      // A burst of pages needs only one write of the latest index. If
      // storage was unavailable, retry on a later verified page.
      if (generation != _generation ||
          dir == null ||
          _savedPageRevision == _pageRevision) {
        return;
      }
      try {
        final file = _pageFile(dir);
        final type = await FileSystemEntity.type(file.path, followLinks: false);
        if (generation != _generation) return;
        if (type == FileSystemEntityType.file ||
            type == FileSystemEntityType.notFound) {
          final revision = _pageRevision;
          await file.writeAsString(jsonEncode(_pages));
          if (generation == _generation) _savedPageRevision = revision;
        }
      } on FileSystemException {
        // A failed hint write only costs bandwidth on a future visit.
      }
    });
  }

  File _pageFile(Directory dir) =>
      File.fromUri(dir.uri.resolve('cover-pages-v1.json'));

  Future<void> _restorePages(Directory dir, int generation) async {
    final file = _pageFile(dir);
    try {
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
              FileSystemEntityType.file ||
          await file.length() > _maxHintsBytes) {
        return;
      }
      final data = jsonDecode(await file.readAsString());
      if (generation != _generation ||
          data is! Map ||
          data.length > _maxPages) {
        return;
      }
      final recent = Map.of(_pages);
      _pages.clear();
      for (final entry in data.entries) {
        final values = entry.value;
        if (recent.containsKey(entry.key) ||
            !_hash.hasMatch(entry.key) ||
            values is! List ||
            values.length > _maxPageImages ||
            !values.every((v) => v is String && _prefix.hasMatch(v))) {
          continue;
        }
        _pages[entry.key] = values.cast<String>().toList();
      }
      _pages.addAll(recent);
      while (_pages.length > _maxPages) {
        _pages.remove(_pages.keys.first);
      }
    } catch (_) {
      // Unreadable or incomplete hints never invalidate saved JPEGs.
    }
  }

  // The companion emits baseline JPEG, 1 or 3 components. Check the dimensions
  // before asking a mobile decoder to allocate memory, even on a cache hit.
  static bool _valid(String key, Uint8List b) {
    if (!_hash.hasMatch(key) ||
        b.length < 24 ||
        b.length > 4096 ||
        b[0] != 0xff ||
        b[1] != 0xd8 ||
        b[b.length - 2] != 0xff ||
        b.last != 0xd9 ||
        sha256.convert(b).toString() != key) {
      return false;
    }
    int word(int i) => (b[i] << 8) | b[i + 1];
    var start = false;
    for (int i = 2; i + 4 <= b.length - 2;) {
      if (b[i] != 0xff) return false;
      final marker = b[i + 1];
      final size = word(i + 2);
      if (size < 2 || i + 2 + size > b.length - 2) return false;
      if (marker == 0xc0) {
        if (start || size < 11 || b[i + 4] != 8) return false;
        final height = word(i + 5), width = word(i + 7), channels = b[i + 9];
        if (width < 1 ||
            width > 128 ||
            height != width ||
            (channels != 1 && channels != 3) ||
            size != 8 + 3 * channels) {
          return false;
        }
        start = true;
      } else if (marker == 0xda) {
        return start && size >= 8 && i + 2 + size < b.length - 2;
      } else if (marker != 0xdb &&
          marker != 0xc4 &&
          marker != 0xdd &&
          marker != 0xfe &&
          (marker < 0xe0 || marker > 0xef)) {
        return false;
      }
      i += size + 2;
    }
    return false;
  }

  // Share a single directory lookup across a page of covers. A missing
  // directory at startup can be temporary (for example, a locked phone).
  Future<void> start() => _started ??= _restore(_generation).whenComplete(() {
    if (_disk == null) _started = null;
  });

  Future<Directory?> _previous(Directory dir) async {
    final path = await previousDirectory?.call();
    if (path == null ||
        path.isEmpty ||
        path == dir.path ||
        !Directory(path).isAbsolute ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.directory) {
      return null;
    }
    return Directory(path);
  }

  // Both locations are private to the app on the same volume. Move only
  // recognized files. A process exit leaves each file in exactly one place,
  // and a newer recording in this directory always takes precedence.
  Future<void> _upgrade(Directory dir, int generation) async {
    if (previousDirectory == null) return;
    try {
      final old = await _previous(dir);
      if (old == null || generation != _generation) return;
      final existing = await _files(dir);
      final slots = {
        for (final (file, _) in existing)
          _name.firstMatch(file.uri.pathSegments.last)?[1],
      };
      final files = await _files(old);
      files.sort((a, b) => b.$2.compareTo(a.$2));
      for (final (file, _) in files) {
        if (generation != _generation) return;
        final name = file.uri.pathSegments.last;
        final match = _name.firstMatch(name);
        if (match == null) continue;
        try {
          final destination = File.fromUri(dir.uri.resolve(name));
          if (slots.contains(match[1]) ||
              await file.length() > 4096 ||
              !_valid(match[2]!, await file.readAsBytes())) {
            await _deleteIfPresent(file);
            continue;
          }
          if (generation != _generation) return;
          if (await FileSystemEntity.type(
                destination.path,
                followLinks: false,
              ) ==
              FileSystemEntityType.notFound) {
            await file.rename(destination.path);
            slots.add(match[1]);
          }
        } on FileSystemException {
          // A purged entry must not hide other covers.
        }
      }
      final hints = _pageFile(old);
      if (generation == _generation &&
          await FileSystemEntity.type(hints.path, followLinks: false) ==
              FileSystemEntityType.file) {
        final target = _pageFile(dir);
        if (await hints.length() <= _maxHintsBytes &&
            await FileSystemEntity.type(target.path, followLinks: false) ==
                FileSystemEntityType.notFound) {
          await hints.rename(target.path);
        } else {
          await _deleteIfPresent(hints);
        }
      }
    } catch (_) {
      // Availability of the previous cache never gates the current store.
    }
  }

  Future<void> _restore(int generation) async {
    try {
      final path = await directory();
      if (path == null || path.isEmpty || !Directory(path).isAbsolute) return;
      final dir = await Directory(path).create(recursive: true);
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      _disk = dir;
      await _upgrade(dir, generation);
      final files = await _files(dir);
      files.sort((a, b) => b.$2.compareTo(a.$2));
      final restored = <String, ({String hash, Uint8List bytes})>{};
      for (final (file, _) in files) {
        if (_generation != generation) return;
        final match = _name.firstMatch(file.uri.pathSegments.last);
        try {
          if (match == null ||
              restored.containsKey(match[1]) ||
              restored.length >= _rowLimit ||
              await file.length() > 4096) {
            if (_generation == generation) await file.delete();
            continue;
          }
          final bytes = await file.readAsBytes();
          if (_generation != generation) return;
          final key = match[2]!;
          if (!_valid(key, bytes)) {
            await file.delete();
            continue;
          }
          restored[match[1]!] = (hash: key, bytes: bytes);
        } on FileSystemException {
          continue;
        }
      }
      if (_generation != generation) return;
      // Do not let a slow directory read replace a new cover or change its age.
      final fresh = Map.of(_items);
      _items.clear();
      _images.clear();
      final stale = <File>[];
      for (final id in restored.keys.toList().reversed) {
        final value = restored[id]!;
        if (fresh.containsKey(id)) {
          if (fresh[id]!.hash == value.hash) {
            _onDisk.add(id);
          } else {
            stale.add(_file(dir, id, value.hash));
          }
        } else {
          _put(id, value.hash, value.bytes);
          _onDisk.add(id);
        }
      }
      for (final entry in fresh.entries) {
        _put(entry.key, entry.value.hash, entry.value.bytes);
      }
      for (final (id, hash) in _trim()) {
        stale.add(_file(dir, id, hash));
      }
      for (final file in stale) {
        if (_generation != generation) break;
        await _deleteIfPresent(file);
      }
      if (_generation == generation) await _restorePages(dir, generation);
    } catch (_) {
      // Missing native support or a storage problem leaves a memory cache.
    }
  }

  File _file(Directory dir, String id, String hash) =>
      File.fromUri(dir.uri.resolve('$id-$hash.jpg'));

  Future<void> _deleteIfPresent(File file) async {
    if (await file.exists()) await file.delete();
  }

  Future<List<(File, DateTime)>> _files(Directory dir) async {
    final files = <(File, DateTime)>[];
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File) continue;
      final name = file.uri.pathSegments.last;
      if (!_name.hasMatch(name) && !_legacy.hasMatch(name)) continue;
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file) {
        files.add((file, stat.modified));
      }
    }
    return files;
  }

  void accept(String scope, String key, String encoded, {String slot = ''}) {
    if (!_scope.hasMatch(scope) || !_hash.hasMatch(key)) return;
    final id = '$scope-${_hash.hasMatch(slot) ? slot : key}';
    final current = _items[id];
    if (current != null && current.hash == key) {
      _put(id, key, current.bytes);
      if (!_onDisk.contains(id)) _save(id, key, const []);
      return;
    }
    var bytes = lookup(scope, key);
    if (bytes == null) {
      if (encoded.isEmpty || encoded.length > 5500) return;
      try {
        bytes = base64Decode(encoded);
      } on FormatException {
        return;
      }
      if (!_valid(key, bytes)) return;
    }
    _put(id, key, bytes);
    final obsolete = <(String, String)>[
      if (current != null) (id, current.hash),
      ..._trim(),
    ];
    _save(id, key, obsolete);
  }

  // A fresh, verified reference can reattempt a failed write without another
  // transfer. Never retry over Bluetooth or persist a superseded generation.
  void _save(String id, String key, List<(String, String)> obsolete) {
    final generation = _generation;
    final ready = start();
    _writes = _writes.then((_) async {
      try {
        await ready;
        final dir = _disk;
        if (generation != _generation || dir == null) return;
        for (final (stale, hash) in obsolete) {
          await _deleteIfPresent(_file(dir, stale, hash));
        }
        final entry = _items[id];
        if (generation == _generation &&
            entry?.hash == key &&
            !_onDisk.contains(id)) {
          if (!await dir.exists()) {
            _onDisk.clear();
            await dir.create(recursive: true);
          }
          await _file(dir, id, key).writeAsBytes(entry!.bytes);
          if (generation == _generation && _items[id]?.hash == key) {
            _onDisk.add(id);
          }
        }
      } catch (_) {
        // Disk errors must never make a music action fail.
      }
    });
  }

  // Recheck disk entries on demand, away from the BLE path.
  Future<void> checkSaved() async {
    final generation = _generation;
    await _writes;
    final dir = _disk;
    if (dir == null || generation != _generation || _onDisk.isEmpty) return;
    final missing = <String, String>{};
    for (final id in _onDisk.toList()) {
      if (generation != _generation) return;
      final item = _items[id];
      if (item == null) continue;
      try {
        final file = _file(dir, id, item.hash);
        if (await FileSystemEntity.type(file.path, followLinks: false) ==
                FileSystemEntityType.file &&
            await file.length() == item.bytes.length &&
            sha256.convert(await file.readAsBytes()).toString() == item.hash) {
          continue;
        }
      } on FileSystemException {
        // A missing or unreadable file is no longer a confirmed save.
      }
      missing[id] = item.hash;
    }
    if (generation != _generation) return;
    for (final e in missing.entries) {
      if (_items[e.key]?.hash == e.value) _onDisk.remove(e.key);
    }
  }

  Future<void> get settled => _writes;

  Future<void> clear() {
    // Begin restoration with the previous generation even before first use.
    final ready = start();
    _generation++;
    _onDisk.clear();
    _items.clear();
    _images.clear();
    _pages.clear();
    _pageRevision = _savedPageRevision = 0;
    final task = _writes.then((_) async {
      await ready;
      final dir = _disk;
      if (dir == null) {
        if (previousDirectory != null) {
          throw const FileSystemException('Storage unavailable');
        }
        return;
      }
      Future<void> removeFrom(Directory folder) async {
        if (await FileSystemEntity.type(folder.path, followLinks: false) !=
            FileSystemEntityType.directory) {
          return;
        }
        for (final (file, _) in await _files(folder)) {
          await _deleteIfPresent(file);
        }
        await _deleteIfPresent(_pageFile(folder));
      }

      final old = await _previous(dir);
      if (old != null) await removeFrom(old);
      await removeFrom(dir);
    });
    // Report a failed clear to the caller while keeping future saves usable.
    _writes = task.catchError((Object _) {});
    return task;
  }
}
