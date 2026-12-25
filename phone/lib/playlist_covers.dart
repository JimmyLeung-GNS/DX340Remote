part of 'remote.dart';

// Apple Music 7.1 can omit every RecyclerView position on Back or when
// clearing a Downloads search. Retain display slots for complete,
// verified viewports in this session. Never assign
// inferred positions to the rows, alignment logic or playback controls.
class _PreviewPages {
  final _proofs = <String, List<String>>{};
  final _ambiguous = <String>{};
  Object? _location;
  final _restored = <String, String>{};

  void capture(Remote r, List<Json> rows) {
    final run = r._run;
    final songs = r.appleSection == 'Songs' && r.songQuery.isEmpty;
    if (run == null ||
        run.expired ||
        (songs
            ? !r.hasSongSearch || run.canReturn
            : r.appleSection != 'Playlists' || r.appleLayout != 'playlists') ||
        r.library['title'] != r.appleSection ||
        r.library['scopeSource'] != Remote.appleMusic ||
        r.library['scopeEpoch'] != r.state['sourceEpoch'] ||
        textValue(r.state['sourceEpoch']).isEmpty ||
        rows.length < 2 ||
        rows.length != run._live.length) {
      return;
    }
    if (_location != run.location) {
      _location = run.location;
      _restored.clear();
    }
    final slots = <String, String>{};
    for (final row in rows) {
      final key = songs
          ? _SongCoverSearch._identity(row)
          : textValue(row['rowKey']);
      if (row['browsable'] != !songs ||
          row['playable'] != songs ||
          textValue(row['title']).trim().isEmpty ||
          (songs ? key.isEmpty : !RegExp(r'^[0-9a-f]{32}$').hasMatch(key)) ||
          slots.containsKey(key)) {
        return;
      }
      slots[key] = CoverStore.slot(r.appleSection, row);
    }
    final signature = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              r.appleSection,
              run.canReturn,
              run.hasMore,
              ...slots.keys,
            ]),
          ),
        )
        .toString();
    if (_ambiguous.contains(signature)) return;
    final positions = slots.values.toList();
    final known = _proofs[signature];
    if (positions.every((value) => value.isNotEmpty)) {
      if (known != null && !listEquals(known, positions)) {
        _proofs.remove(signature);
        _restored.clear();
        if (_ambiguous.length < 32) _ambiguous.add(signature);
      } else if (_proofs.length < 32 && _ambiguous.length < 32) {
        _proofs[signature] = positions;
      }
      return;
    }
    if (known == null ||
        positions.any((value) => value.isNotEmpty) ||
        run.page != 0 ||
        run.rows.length != rows.length) {
      return;
    }
    for (var i = 0; i < rows.length; i++) {
      _restored[textValue(rows[i]['id'])] = known[i];
    }
  }

  String slot(_LibraryRun? run, Json row) {
    if (run == null ||
        run.expired ||
        run.location != _location ||
        !_restored.containsKey(row['id'])) {
      return '';
    }
    for (final original in run.rows.take(_restored.length)) {
      if (row['id'] == original['id'] && _LibraryRun._matches(original, row)) {
        return _restored[row['id']]!;
      }
    }
    return '';
  }
}

// Long Apple Music playlists sometimes lose every RecyclerView position
// after page zero. Build display-only slots from a numbered start and a
// chain of overlapping, verified pages. The chain commits to every earlier
// label, including versions. It is never fed into list alignment or taps.
class _PlaylistPreviews {
  _PlaylistPreviews(this.parent);
  final String parent;
  final _entries = <String, ({String identity, String slot})>{};
  final _counts = <String, int>{};
  final _chain = <String>[];
  int _page = -1;

  String _next(String previous, String identity) => sha256
      .convert(utf8.encode('playlist-preview-v1:$previous:$identity'))
      .toString();

  void capture(_LibraryRun run) {
    final live = run._live;
    final start = run._start;
    final prefix = _chain.length;
    if (run.expired ||
        run.page != _page + 1 ||
        live.length < 2 ||
        run.rows.length > 350 ||
        run.end != run.rows.length ||
        run.end <= prefix) {
      return;
    }
    final keys = live.map(_SongCoverSearch._identity).toList();
    if (keys.contains('')) return;
    if (prefix == 0) {
      final first = live.first['position'];
      if (start != 0 ||
          first is! int ||
          live.indexed.any((e) => e.$2['position'] != first + e.$1)) {
        return;
      }
    } else {
      if (start >= prefix || !run.canReturn) return;
      // A repeated boundary label cannot identify where two windows meet.
      final anchor = keys.first;
      if (_counts[anchor] != 1 || keys.lastIndexOf(anchor) != 0) return;
      for (var i = 0; i < prefix - start; i++) {
        if (!_LibraryRun._matches(run.rows[start + i], live[i])) return;
      }
    }
    _page = run.page;
    for (var i = prefix - start; i < live.length; i++) {
      final identity = keys[i];
      final previous = _chain.isEmpty ? parent : _chain.last;
      final position = live[i]['position'];
      _chain.add(_next(previous, '${position ?? "-"}:$identity'));
      _counts[identity] = (_counts[identity] ?? 0) + 1;
    }
    for (final (i, row) in live.indexed) {
      if (row['position'] != null) continue;
      final id = textValue(row['id']);
      final saved = (identity: keys[i], slot: _chain[start + i]);
      final previous = _entries[id];
      _entries[id] = previous == null || previous == saved
          ? saved
          : (identity: '', slot: '');
    }
  }

  String slot(String playlist, Json row) {
    if (parent != playlist) return '';
    final entry = _entries[row['id']];
    return entry != null &&
            _counts[entry.identity] == 1 &&
            entry.identity == _SongCoverSearch._identity(row)
        ? entry.slot
        : '';
  }
}

typedef _CoverTarget = ({String title, String artist, String slot});

// Snapshot only display proofs, never a collection ID or a playback target.
// Reopen the playlist and compare the entire prefix before saving any hits.
class _PlaylistCoverReturn {
  _PlaylistCoverReturn(Remote r)
    : scroll = r.listScrollLocation!,
      page = r.page,
      rows = [
        for (final item in r.libraryRows)
          (_SongCoverSearch._identity(item), r._previewSlot(item)),
      ];

  final int page;
  final Object scroll;
  final List<(String, String)> rows;

  bool matches(Remote r) {
    final items = r.libraryRows;
    if (items.length > rows.length) return false;
    for (var i = 0; i < items.length; i++) {
      final row = items[i];
      if (rows[i].$1.isEmpty ||
          rows[i].$1 != _SongCoverSearch._identity(row) ||
          rows[i].$2 != r._previewSlot(row)) {
        return false;
      }
    }
    return true;
  }
}

/// One foreground request to find artwork hidden by Apple Music's controls.
/// Only ordinary, checked Downloaded pages are used. Do not keep any action
/// IDs from the original playlist or use a search result to select music.
class _CoverBatch {
  _CoverBatch(
    this.player,
    this.scope,
    this.playlist,
    this.title,
    this.tracks,
    this.pageLimit, {
    this.songs,
    this.detail,
  });
  final _SongCoverReturn? songs;
  final _PlaylistCoverReturn? detail;
  final String player;
  final String scope;
  final String playlist;
  final String title;
  final List<_CoverTarget> tracks;
  final int pageLimit;
  bool get folders => songs == null && playlist.isEmpty;
  final age = Stopwatch()..start();
  int index = 0;
  int found = 0;
  Completer<bool>? _pending;
  String _revision = '';

  bool active(Remote r) =>
      r._coverBatchRead == this &&
      !r._disposed &&
      r._tab == 1 &&
      r._foreground &&
      r._previews &&
      r.canWake &&
      r.can('canBrowse') &&
      r.assistedReady &&
      r.scope == scope &&
      r._coverScope == player &&
      !r.mutationPending &&
      !r._cancelling &&
      !r.libraryInvalidated &&
      age.elapsed < const Duration(seconds: 90);

  void finish(bool ok) {
    final c = _pending;
    if (c != null && !c.isCompleted) c.complete(ok);
  }

  void observe(Remote r, Json next) {
    if (_pending == null) return;
    if (!active(r)) {
      finish(false);
      return;
    }
    if (next['loading'] == true || next['revision'] == _revision) return;
    finish(
      identical(r.library, next) &&
          r._run?.assisted == true &&
          r._run?.fromBeginning == true &&
          next['page'] == 0 &&
          next['scopeSource'] == Remote.appleMusic &&
          next['scopeEpoch'] == r.state['sourceEpoch'],
    );
  }

  Future<bool> _read(Remote r, Json request) async {
    if (!active(r) || r.libraryLoading) return false;
    _revision = textValue(r.library['revision']);
    final arrival = _pending = Completer<bool>();
    r._libraryIntent = false;
    if (!await r._browse(request) || !active(r)) return false;
    final ok = await arrival.future.timeout(
      const Duration(seconds: 22),
      onTimeout: () => false,
    );
    _pending = null;
    return ok &&
        active(r) &&
        !r.libraryLoading &&
        textValue(r.library['requestedParent']) == textValue(request['parent']);
  }

  Future<bool> run(Remote r) async {
    r._collectionCover = null;
    if (songs case final view?) return _songs(r, view);
    if (folders) {
      for (final target in tracks) {
        index++;
        if (!await _open(r, target.slot, target.title)) return false;
        if (r.collectionCover != null) found++;
        r._collectionCover = null;
      }
      index++;
      if (!await _list(r)) return false;
      await r.covers.settled;
      return active(r);
    }
    if (!await _read(r, {'section': 'Songs'}) ||
        !r.hasSongSearch ||
        r.songQuery.isNotEmpty) {
      return false;
    }
    final images = <String, String>{};
    for (final track in tracks) {
      if (!active(r)) return false;
      index++;
      // A search can include live versions, remixes and other artists.
      // Only the exact title and artist on a complete page can contribute.
      if (!await _read(r, {
            'parent': _LibraryRun.searchSongs,
            'songQuery': track.title,
          }) ||
          !r.hasSongSearch ||
          r.songQuery != track.title) {
        return false;
      }
      if (r.listHasMore || r._run!.canReturn) continue;
      final page = r.libraryRows;
      if (page.any((row) => _SongCoverSearch._identity(row).isEmpty)) continue;
      final exact = page.where(
        (row) => row['title'] == track.title && row['subtitle'] == track.artist,
      );
      if (exact.length != 1) continue;
      final hit = exact.single;
      final hash = textValue(hit['thumbKey']);
      if (hash.isEmpty ||
          r.covers.lookup(player, hash) == null ||
          r.covers.lookup(player, '', slot: track.slot) != null) {
        continue;
      }
      images[track.slot] = hash;
    }
    if (!active(r)) return false;
    index++;
    if (!await _open(r, playlist, title)) return false;
    final fresh = r._run!;
    final view = detail!;
    for (var step = 0; step <= view.page; step++) {
      if (!active(r) ||
          !identical(fresh, r._run) ||
          fresh.page != step ||
          !r._matchesCollection ||
          r._collectionCover?['slot'] != playlist ||
          r.library['albumTracks'] == true ||
          r.library['scopeSource'] != Remote.appleMusic ||
          r.library['scopeEpoch'] != r.state['sourceEpoch'] ||
          !view.matches(r)) {
        return false;
      }
      if (view.rows.length == fresh.rows.length) {
        fresh.scrollLocation = view.scroll;
        return _save(r, images);
      }
      if (step == view.page ||
          !fresh.hasMore ||
          !await r._moveList(
            fresh,
            forward: true,
            stillRequested: () => active(r),
          )) {
        return false;
      }
    }
    return false;
  }

  Future<bool> _save(Remote r, Map<String, String> images) async {
    for (final entry in images.entries) {
      if (r.covers.lookup(player, '', slot: entry.key) != null) continue;
      r.covers.accept(player, entry.value, '', slot: entry.key);
      if (r.covers.lookup(player, '', slot: entry.key) != null) found++;
    }
    await r.covers.settled;
    return active(r);
  }

  Future<bool> _songs(Remote r, _SongCoverReturn view) async {
    final images = <String, String>{};
    final pairs = <int, List<String>>{};
    for (final target in tracks) {
      if (!active(r) || !r.hasSongSearch) return false;
      index++;
      if (images.containsKey(target.slot)) continue;
      if (!await _read(r, {
            'parent': _LibraryRun.searchSongs,
            'songQuery': target.title,
          }) ||
          !r.hasSongSearch ||
          r.songQuery != target.title) {
        return false;
      }
      // The search can include remixes, live versions and matches on the
      // artist. Match complete identities only on a complete page.
      if (r.listHasMore || r._run!.canReturn) continue;
      final results = r.libraryRows;
      if (results.any((row) => _SongCoverSearch._identity(row).isEmpty)) {
        continue;
      }
      final identity = view.rows
          .singleWhere((row) => row.slot == target.slot)
          .identity;
      // A full search can contain another requested title with a suffix.
      // Reuse only an identical *unique* row in both lists. An equal-title
      // pair always requires its own complete query and neighbour checks.
      for (final other in tracks.skip(index)) {
        if (!other.title.startsWith('${target.title} ') ||
            images.containsKey(other.slot)) {
          continue;
        }
        final id = view.rows.singleWhere((s) => s.slot == other.slot).identity;
        if (view.indices[id]?.length != 1) continue;
        final exact = results.where(
          (row) => _SongCoverSearch._identity(row) == id,
        );
        if (exact.length != 1) continue;
        final key = textValue(exact.single['thumbKey']);
        if (key.isNotEmpty && r.covers.lookup(player, key) != null) {
          images[other.slot] = key;
        }
      }
      final matches = results
          .where((row) => _SongCoverSearch._identity(row) == identity)
          .toList();
      final pair = view.pairStart(identity);
      if (pair != null) {
        // Never fill a pair from one pictured row or a partial group.
        if (matches.length != 2 ||
            !identical(matches.first, results.first) ||
            !identical(matches.last, results[1])) {
          continue;
        }
        final keys = matches.map((row) => textValue(row['thumbKey'])).toList();
        if (keys.first != keys.last &&
            keys.every((key) => r.covers.lookup(player, key) != null)) {
          pairs[pair] = keys;
        }
        continue;
      }
      if (matches.length != 1) continue;
      final key = textValue(matches.single['thumbKey']);
      if (key.isNotEmpty && r.covers.lookup(player, key) != null) {
        images[target.slot] = key;
      }
    }

    index++;
    if (!await _read(r, {'parent': _LibraryRun.searchSongs, 'songQuery': ''}) ||
        !r.hasSongSearch ||
        r.songQuery.isNotEmpty) {
      return false;
    }
    // Clearing the filter can leave Apple Music at the very top without
    // emitting a scroll range. One ordinary section read can recover it.
    // Never retry a changed order, a failed request or an interrupted job.
    if (view.missingNumbers(r.libraryRows) &&
        (!await _read(r, {'section': 'Songs'}) ||
            !r.hasSongSearch ||
            r.songQuery.isNotEmpty)) {
      return false;
    }
    final fresh = r._run!;
    for (var step = 0; step <= pageLimit; step++) {
      if (!active(r) ||
          !identical(r._run, fresh) ||
          !r.hasSongSearch ||
          r.songQuery.isNotEmpty ||
          fresh.page != step ||
          !view.matches(fresh.rows)) {
        return false;
      }
      if (fresh.rows.length == view.rows.length) {
        // PageStorage may restore only the offset. Every live control and
        // its revision belongs to the newly issued unfiltered list.
        fresh.scrollLocation = view.scroll;
        for (final entry in pairs.entries) {
          // Reject a conflicting before, after, or saved picture for either
          // member. Never overwrite an image or reuse an inferred row ID.
          final start = entry.key;
          final keys = entry.value;
          bool agrees(int k) {
            final row = view.rows[start + k];
            final live = textValue(fresh.rows[start + k]['thumbKey']);
            final saved = r.covers.lookup(player, '', slot: row.slot);
            return (row.key.isEmpty || row.key == keys[k]) &&
                (live.isEmpty || live == keys[k]) &&
                (saved == null ||
                    listEquals(saved, r.covers.lookup(player, keys[k])));
          }

          if (!agrees(0) || !agrees(1)) continue;
          for (final (k, key) in keys.indexed) {
            images[view.rows[start + k].slot] = key;
          }
        }
        return _save(r, images);
      }
      if (step == pageLimit ||
          !fresh.hasMore ||
          !await r._moveList(
            fresh,
            forward: true,
            stillRequested: () => active(r),
          )) {
        return false;
      }
    }
    return false;
  }

  Future<bool> _list(Remote r) async =>
      await _read(r, {'section': 'Playlists'}) &&
      r.appleSection == 'Playlists' &&
      r.appleLayout == 'playlists' &&
      r.library['title'] == 'Playlists';

  // Only fresh rows with explicit positions can authorize a folder read.
  // A missing position on Back may restore an image, never an action.
  Future<bool> _open(Remote r, String slot, String label) async {
    if (!await _list(r)) return false;
    final run = r._run!;
    Json? item;
    for (int step = 0; step <= pageLimit; step++) {
      if (step > 0 &&
          (!active(r) ||
              !await r._moveList(
                run,
                forward: true,
                stillRequested: () => active(r),
              ))) {
        return false;
      }
      if (!active(r) ||
          !identical(run, r._run) ||
          run.page != step ||
          r.library['scopeSource'] != Remote.appleMusic ||
          r.library['scopeEpoch'] != r.state['sourceEpoch']) {
        return false;
      }
      final matches = run._live
          .where(
            (row) =>
                row['browsable'] == true &&
                row['playable'] == false &&
                row['title'] == label &&
                CoverStore.slot('Playlists', row) == slot,
          )
          .toList();
      if (matches.length == 1) {
        item = matches.single;
        break;
      }
      if (matches.isNotEmpty || !run.hasMore) return false;
    }
    if (item == null) return false;
    final id = textValue(item['id']);
    if (id.isEmpty || !active(r)) return false;
    r._collectionCover = {
      'title': label,
      'artist': item['subtitle'],
      'id': id,
      'section': 'Playlists',
      'playlistPage': run.page,
      'thumbKey': item['thumbKey'],
      'slot': slot,
    };
    if (!await _read(r, {'parent': id}) ||
        !r._matchesCollection ||
        r.library['albumTracks'] == true ||
        r.library['title'] != label) {
      return false;
    }
    return active(r);
  }
}

extension LibraryCovers on Remote {
  bool get findingCovers => _coverBatchRead != null;
  String get coverProgress {
    final job = _coverBatchRead;
    if (job == null) return '';
    if (job.index == 0) return 'Opening Downloads…';
    if (job.index > job.tracks.length) {
      if (job.songs != null) return 'Returning to All songs…';
      return job.folders ? 'Returning to Playlists…' : 'Returning to playlist…';
    }
    return 'Finding covers · ${job.index} of ${job.tracks.length}';
  }

  _CoverBatch? _missingTracks({List<int> visible = const []}) {
    if (_run?.filtering == true) return null;
    if (appleSection == 'Songs') return _missingSongs(visible);
    if (appleSection == 'Playlists' &&
        appleLayout == 'playlists' &&
        _coverSection &&
        canWake &&
        fromBeginning &&
        page <= 3 &&
        library['scopeSource'] == Remote.appleMusic &&
        library['scopeEpoch'] == state['sourceEpoch']) {
      final rows = libraryRows;
      final targets = <_CoverTarget>[];
      for (final i in <int>{
        for (final i in visible)
          if (i >= 0 && i < rows.length) i,
        for (var i = 0; i < rows.length; i++) i,
      }) {
        final row = rows[i];
        final title = textValue(row['title']);
        final slot = _previewSlot(row);
        if (slot.isEmpty ||
            title.trim().isEmpty ||
            title.length >= 128 ||
            row['browsable'] != true ||
            row['playable'] != false ||
            textValue(row['thumbKey']).isNotEmpty ||
            thumbnail(row) != null ||
            rows.where((other) => other['title'] == title).length != 1) {
          continue;
        }
        targets.add((title: title, artist: '', slot: slot));
        if (targets.length == 4) break;
      }
      return targets.isEmpty
          ? null
          : _CoverBatch(_coverScope, scope, '', '', targets, page);
    }
    final parentPage = _collectionCover?['playlistPage'];
    if (_disposed ||
        !_foreground ||
        _tab != 1 ||
        !_previews ||
        !canWake ||
        !can('canBrowse') ||
        !assistedReady ||
        !_matchesCollection ||
        !fromBeginning ||
        libraryInvalidated ||
        library['albumTracks'] == true ||
        library['scopeSource'] != Remote.appleMusic ||
        library['scopeEpoch'] != state['sourceEpoch'] ||
        _collectionCover?['section'] != 'Playlists' ||
        parentPage is! int ||
        parentPage < 0 ||
        parentPage > 3) {
      return null;
    }
    final parent = textValue(_collectionCover?['slot']);
    if (parent.isEmpty ||
        libraryRows.length > 350 ||
        page > 6 ||
        _run?.end != libraryRows.length) {
      return null;
    }
    final source = libraryRows;
    final seen = <String>{};
    final repeated = <String>{};
    for (final row in source) {
      final label = textValue(row['title']);
      if (!seen.add(label)) repeated.add(label);
    }
    final tracks = <_CoverTarget>[];
    final order = <int>{
      for (final i in visible)
        if (i >= 0 && i < source.length) i,
      for (var i = 0; i < source.length; i++) i,
    };
    for (final i in order) {
      final row = source[i];
      if (textValue(row['thumbKey']).isNotEmpty) continue;
      final title = textValue(row['title']);
      final artist = textValue(row['subtitle']);
      final slot = _previewSlot(row);
      if (slot.isEmpty ||
          !Remote.validSongQuery(title) ||
          repeated.contains(title) ||
          title.isEmpty ||
          artist.trim().isEmpty ||
          artist.length >= 64 ||
          _SongCoverSearch._identity(row).isEmpty ||
          thumbnail(row) != null) {
        continue;
      }
      tracks.add((title: title, artist: artist, slot: slot));
      if (tracks.length == 4) break;
    }
    return tracks.isEmpty
        ? null
        : _CoverBatch(
            _coverScope,
            scope,
            parent,
            textValue(library['title']),
            tracks,
            parentPage,
            detail: _PlaylistCoverReturn(this),
          );
  }

  // Read at most four titles from the most recently loaded songs first.
  // Stop before a long return would leave the phone busy for minutes.
  _CoverBatch? _missingSongs(List<int> visible) {
    final run = _run;
    if (run == null ||
        !_coverSection ||
        !hasSongSearch ||
        songQuery.isNotEmpty ||
        !fromBeginning ||
        page > 6 ||
        run.end != run.rows.length ||
        run.rows.isEmpty ||
        run.rows.length > 350) {
      return null;
    }
    final view = _SongCoverReturn(run);
    for (final row in view.rows) {
      if (row.slot.isEmpty || row.identity.isEmpty) return null;
    }
    final targets = <_CoverTarget>[];
    final titles = <String>{};
    final priority = <int>{
      for (final i in visible)
        if (i >= 0 && i < run.rows.length) i,
    };
    final order = <int>{
      ...priority,
      for (int i = run.rows.length - 1; i >= 0; i--) i,
    };
    for (final i in order) {
      final row = run.rows[i];
      final saved = view.rows[i];
      final title = textValue(row['title']);
      if (saved.key.isNotEmpty ||
          (view.indices[saved.identity]!.length != 1 &&
              view.pairStart(saved.identity) == null) ||
          !Remote.validSongQuery(title) ||
          thumbnail(row) != null ||
          !titles.add(title)) {
        continue;
      }
      targets.add((
        title: title,
        artist: textValue(row['subtitle']),
        slot: saved.slot,
      ));
      if (targets.length == 4) break;
    }
    final indices = {for (final (i, row) in view.rows.indexed) row.slot: i};
    targets.sort((a, b) {
      final left = indices[a.slot]!;
      final right = indices[b.slot]!;
      if (priority.contains(left) != priority.contains(right)) {
        return priority.contains(left) ? -1 : 1;
      }
      return left.compareTo(right);
    });
    return targets.isEmpty
        ? null
        : _CoverBatch(_coverScope, scope, '', '', targets, page, songs: view);
  }

  int get missingLibraryCovers => _missingTracks()?.tracks.length ?? 0;

  void _endCoverRead() {
    final job = _coverBatchRead;
    if (job == null) return;
    _coverBatchRead = null;
    _libraryIntent = false;
    job.finish(false);
  }

  void stopFindingCovers() {
    _endCoverRead();
    _notifyCoverResult();
  }

  Future<int?> findLibraryCovers(
    Object location, {
    List<int> visible = const [],
    void Function()? onInterrupted,
  }) async {
    if (busy ||
        libraryLoading ||
        location != listLocation ||
        _lyricRequest != null) {
      return null;
    }
    final job = _missingTracks(visible: visible);
    if (job == null) return null;
    _coverBatchRead = job;
    _lastSection = job.songs != null ? 'Songs' : 'Playlists';
    try {
      if (await job.run(this)) return job.found;
      if (identical(_coverBatchRead, job) &&
          _tab == 1 &&
          _foreground &&
          !_disposed &&
          authorized &&
          job.scope == scope &&
          job.player == _coverScope &&
          !mutationPending &&
          !libraryInvalidated &&
          error == null) {
        onInterrupted?.call();
      }
      return null;
    } finally {
      if (_coverBatchRead == job) stopFindingCovers();
    }
  }
}
