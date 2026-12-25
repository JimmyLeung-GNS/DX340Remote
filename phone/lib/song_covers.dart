part of 'remote.dart';

typedef _SongStamp = ({String identity, String slot, int position, String key});

// Retain a scroll offset only after re-reading the same numbered prefix.
// Never transfer a collection, row ID or gesture across the search.
class _SongCoverReturn {
  _SongCoverReturn(_LibraryRun run)
    : scroll = run.scrollLocation,
      rows = _SongCoverSearch.snapshot(run.rows) {
    for (final (i, row) in rows.indexed) {
      (indices[row.identity] ??= []).add(i);
    }
  }

  final Object scroll;
  final List<_SongStamp> rows;
  final indices = <String, List<int>>{};

  // Filtering All songs preserves the order of equal labels on the supported
  // source. Only handle a whole pair with two unique, numbered neighbours.
  // This rule must never be used for playlists, which have their own order.
  int? pairStart(String identity) {
    final group = indices[identity];
    if (group == null || group.length != 2) return null;
    final i = group.first;
    if (group.last != i + 1 || i == 0 || i + 2 >= rows.length) return null;
    final left = rows[i - 1];
    final right = rows[i + 2];
    if (indices[left.identity]!.length != 1 ||
        indices[right.identity]!.length != 1 ||
        rows[i].position != left.position + 1 ||
        rows[i + 1].position != left.position + 2 ||
        right.position != left.position + 3) {
      return null;
    }
    return i;
  }

  bool missingNumbers(List<Json> items) =>
      items.length >= 2 &&
      items.length <= rows.length &&
      items.indexed.every(
        (entry) =>
            entry.$2['position'] == null &&
            _SongCoverSearch._identity(entry.$2) == rows[entry.$1].identity,
      );

  bool matches(List<Json> visible) {
    if (visible.length > rows.length) return false;
    for (final (i, row) in visible.indexed) {
      final expected = rows[i];
      if (expected.identity.isEmpty ||
          expected.position < 0 ||
          expected.slot.isEmpty ||
          expected.position != row['position'] ||
          expected.identity != _SongCoverSearch._identity(row)) {
        return false;
      }
    }
    return true;
  }
}

// A filtered result has its own row numbers. Never use those numbers to
// write All songs slots. Carry only hashes and order across one deliberate
// Search downloads request, never a row ID, play gesture or source path.
class _SongCoverSearch {
  _SongCoverSearch(this.player, this.scope, this.query, this.rows);
  final String player;
  final String scope;
  final String query;
  final List<_SongStamp> rows;
  final _age = Stopwatch()..start();

  static String _identity(Json row) {
    final title = textValue(row['title']);
    final artist = textValue(row['subtitle']);
    final key = textValue(row['rowKey']);
    if (row['playable'] != true ||
        row['browsable'] != false ||
        title.trim().isEmpty ||
        artist.trim().isEmpty ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(key)) {
      return '';
    }
    return sha256
        .convert(utf8.encode(jsonEncode([key, title, artist])))
        .toString();
  }

  static List<_SongStamp> snapshot(List<Json> source) => [
    for (final row in source)
      (
        identity: _identity(row),
        slot: CoverStore.slot('Songs', row),
        position: row['position'] is int ? row['position'] as int : -1,
        key: textValue(row['thumbKey']),
      ),
  ];

  static _SongCoverSearch? begin(Remote r, String query) {
    if (!r._coverSection ||
        !r.hasSongSearch ||
        query.isEmpty ||
        r.songQuery.isNotEmpty ||
        r.libraryRows.length > 10000) {
      return null;
    }
    final rows = snapshot(r.libraryRows);
    if (!rows.any((row) => row.key.isEmpty && row.slot.isNotEmpty)) return null;
    return _SongCoverSearch(r._coverScope, r.scope, query, rows);
  }

  // Offer one explicit search at a time. Prefer the shared first word
  // of consecutive missing songs, otherwise look up the whole title.
  static String suggest(Remote r) {
    if (!r._coverSection || !r.hasSongSearch || r.songQuery.isNotEmpty) {
      return '';
    }
    final source = r.libraryRows;
    String first = '';
    for (final row in source.take(100)) {
      if (textValue(row['thumbKey']).isNotEmpty ||
          CoverStore.slot('Songs', row).isEmpty ||
          _identity(row).isEmpty ||
          r.thumbnail(row) != null) {
        if (first.isNotEmpty) break;
        continue;
      }
      final title = textValue(row['title']).trim();
      if (!Remote.validSongQuery(title)) continue;
      if (first.isEmpty) {
        first = title;
        continue;
      }
      final word = first.split(RegExp(r'\s+')).first;
      if (title != first &&
          word.length >= 4 &&
          title.toLowerCase().startsWith('${word.toLowerCase()} ')) {
        return word;
      }
      break;
    }
    return first;
  }

  void fill(Remote r, Json frame, List<Json> results) {
    if (_age.elapsed > const Duration(seconds: 30) ||
        !r._coverSection ||
        !r.hasSongSearch ||
        r._coverScope != player ||
        r.scope != scope ||
        r.songQuery != query ||
        frame['requestedParent'] != _LibraryRun.searchSongs ||
        frame['page'] != 0 ||
        frame['nextPage'] != null ||
        textValue(frame['previousId']).isNotEmpty ||
        results.isEmpty ||
        results.length > 50) {
      return;
    }
    final keys = results.map(_identity).toList();
    if (keys.contains('') || keys.toSet().length != keys.length) return;
    final indices = <String, int>{};
    for (final (i, row) in rows.indexed) {
      indices[row.identity] = indices.containsKey(row.identity) ? -1 : i;
    }
    for (final (i, result) in results.indexed) {
      final index = indices[keys[i]];
      if (index == null || index < 0) continue;
      final row = rows[index];
      if (row.key.isNotEmpty ||
          row.slot.isEmpty ||
          r.covers.lookup(player, '', slot: row.slot) != null) {
        continue;
      }
      final title = textValue(result['title']).toLowerCase();
      if (!title.contains(query.toLowerCase())) continue;
      // Partial searches need a unique adjacent song in the same order on
      // both complete results and the original numbered list. A lone match
      // requires a search for the entire title and an exact artist too.
      bool neighbor(int delta) {
        final j = i + delta;
        final k = index + delta;
        return j >= 0 &&
            j < keys.length &&
            k >= 0 &&
            k < rows.length &&
            indices[keys[j]] == k &&
            rows[k].position == row.position + delta &&
            rows[k].slot.isNotEmpty;
      }

      if (keys.length == 1
          ? title != query.toLowerCase()
          : !neighbor(-1) && !neighbor(1)) {
        continue;
      }
      final hash = textValue(result['thumbKey']);
      if (hash.isNotEmpty && r.covers.lookup(player, hash) != null) {
        r.covers.accept(player, hash, '', slot: row.slot);
      }
    }
  }
}
