part of 'remote.dart';

enum PlaylistAction {
  start('playlistPlayId'),
  shuffle('playlistShuffleId');

  const PlaylistAction(this.key);
  final String key;
}

/// One visible list. Only the most recent assisted viewport has live actions.
/// Old rows retain their display identity, never authority to click an old ID.
class _LibraryRun {
  _LibraryRun(this.scope, this.frame)
    : assisted = frame['uiAssisted'] == true,
      parent = textValue(frame['requestedParent']),
      startPage = frame['page'] as int,
      rows = objects(frame['items']) {
    _live = rows.toList();
    _first = frame;
    _recordPositions(0, rows);
    _exhausted = frame['nextPage'] == null;
    fromBeginning = startPage == 0 && textValue(frame['previousId']).isEmpty;
  }

  late final bool fromBeginning;
  final String scope;
  final bool assisted;
  final String parent;
  // A saved folder may retain its scroll offset, never a pending interaction.
  Object scrollLocation = Object();
  _PlaylistPreviews? playlistPreviews;
  bool filtering = false;
  Object location = Object();
  Object gesture = Object();
  String get continuation =>
      frame['musicFolder'] == true ? textValue(frame['parent']) : parent;
  final int startPage;
  final List<Json> rows;
  Json frame;
  late final Json _first;
  int _start = 0;
  late List<Json> _live;
  final Map<int, int> _positions = {};
  final Map<int, int> _at = {};
  bool _exhausted = false;
  bool expired = false;
  int get end => _start + _live.length;
  bool get hasMore => !_exhausted && !expired && frame['nextPage'] is int;
  bool get canReturn => assisted && textValue(frame['previousId']).isNotEmpty;
  int get page => frame['page'] as int;
  Json? live(int index) => !assisted
      ? rows[index]
      : index >= _start && index < end
      ? _live[index - _start]
      : null;
  int directionTo(int index) => index < _start ? -1 : 1;

  static bool eligible(Json data) {
    if (data['continuous'] != true ||
        data['page'] is! int ||
        textValue(data['revision']).isEmpty ||
        data['items'] is! List ||
        data['invalidated'] == true) {
      return false;
    }
    final assisted = data['uiAssisted'] == true;
    final items = objects(data['items']);
    final page = data['page'] as int;
    final more = data['nextPage'];
    if (page < 0 ||
        page > 10000 ||
        items.length > 50 ||
        more != null && (more is! int || more != page + 1 || items.isEmpty) ||
        ((assisted || data['musicFolder'] == true) &&
            textValue(data['collectionId']).isEmpty) ||
        data['musicFolder'] == true && textValue(data['parent']).isEmpty ||
        assisted && more != null && textValue(data['parent']).isEmpty) {
      return false;
    }
    final ids = <String>{};
    int? last;
    for (final item in items) {
      final id = textValue(item['id']);
      if (id.isEmpty ||
          !ids.add(id) ||
          (assisted && textValue(item['rowKey']).isEmpty)) {
        return false;
      }
      final p = item['position'];
      if (p != null) {
        if (p is! int || p < 0 || (last != null && p <= last)) return false;
        last = p;
      }
    }
    return true;
  }

  bool _sameCollection(Json next) =>
      eligible(next) &&
      frame['title'] == next['title'] &&
      frame['appleSection'] == next['appleSection'] &&
      frame['appleSongQuery'] == next['appleSongQuery'] &&
      frame['appleLayout'] == next['appleLayout'] &&
      frame['collectionId'] == next['collectionId'] &&
      frame['total'] == next['total'] &&
      frame['musicFolder'] == next['musicFolder'] &&
      assisted == (next['uiAssisted'] == true) &&
      (assisted ||
          (frame['revision'] == next['revision'] &&
              frame['parent'] == next['parent'] &&
              continuation == textValue(next['requestedParent'])));

  static bool _matches(Json a, Json b) =>
      a['rowKey'] == b['rowKey'] &&
      a['title'] == b['title'] &&
      a['subtitle'] == b['subtitle'] &&
      a['browsable'] == b['browsable'] &&
      a['playable'] == b['playable'];

  // After a long scroll, Downloaded can reopen a top-level section in one
  // request. Only use that route for unambiguous first-page folders. Never
  // carry a playback gesture between collection IDs.
  bool canReopen(int index) {
    if (!assisted ||
        !fromBeginning ||
        page < 3 ||
        index >= _start ||
        parent.isNotEmpty ||
        _first['scopeSource'] != Remote.appleMusic ||
        _first['scopeEpoch'] != frame['scopeEpoch'] ||
        _first['appleSection'] != frame['appleSection'] ||
        !const {
          'Playlists',
          'Artists',
          'Albums',
        }.contains(frame['appleSection']) ||
        _first['title'] != frame['appleSection'] ||
        _first['appleLayout'] !=
            textValue(frame['appleSection']).toLowerCase()) {
      return false;
    }
    final first = objects(_first['items']);
    final keys = <String>{};
    final key = RegExp(r'^[0-9a-f]{32}$');
    return index < first.length &&
        first.every(
          (row) =>
              row['browsable'] == true &&
              row['playable'] == false &&
              row['position'] is int &&
              textValue(row['title']).trim().isNotEmpty &&
              key.hasMatch(textValue(row['rowKey'])) &&
              keys.add(row['rowKey']),
        );
  }

  // This is a new list, never a continuation of the old collection. Require
  // the whole ordered page and all positions, including the untapped rows.
  bool matchesReopen(Json next) {
    if (!eligible(next) ||
        next['uiAssisted'] != true ||
        next['page'] != 0 ||
        (next['requestedParent'] ?? '') != '' ||
        (next['previousId'] ?? '') != '' ||
        next['atEnd'] == true ||
        next['musicFolder'] == true ||
        next['collectionId'] == frame['collectionId'] ||
        next['revision'] == frame['revision'] ||
        next['revision'] == _first['revision'] ||
        next['title'] != _first['title'] ||
        next['appleLayout'] != _first['appleLayout'] ||
        next['appleSection'] != _first['appleSection'] ||
        next['total'] != _first['total'] ||
        next['nextPage'] != _first['nextPage']) {
      return false;
    }
    final first = objects(_first['items']);
    final items = objects(next['items']);
    final oldIds = {
      ...rows.map((row) => row['id']),
      ..._live.map((row) => row['id']),
    };
    return first.length == items.length &&
        items.asMap().entries.every(
          (e) =>
              !oldIds.contains(e.value['id']) &&
              first[e.key]['position'] == e.value['position'] &&
              _matches(first[e.key], e.value),
        );
  }

  // A cold Apple launch may replace its Activity when the screen wakes.
  // Return through the verified first page, with no carried-over action IDs.
  bool get canRetrace =>
      assisted &&
      fromBeginning &&
      page == 1 &&
      canReturn &&
      frame['appleCanRetrace'] == true &&
      _first['scopeSource'] == Remote.appleMusic &&
      frame['scopeSource'] == Remote.appleMusic &&
      _first['scopeEpoch'] == frame['scopeEpoch'] &&
      _first['collectionId'] == frame['collectionId'];

  bool retraced(Json before) =>
      _sameCollection(before) && _samePage(before, frame, _live);

  static bool _samePage(Json before, Json after, List<Json> items) {
    if (after['scopeSource'] != Remote.appleMusic ||
        after['scopeEpoch'] != before['scopeEpoch'] ||
        after['revision'] == before['revision'] ||
        after['albumTracks'] != before['albumTracks'] ||
        after['page'] != before['page'] ||
        after['nextPage'] != before['nextPage'] ||
        after['atEnd'] != before['atEnd'] ||
        (textValue(after['previousId']).isEmpty !=
            textValue(before['previousId']).isEmpty)) {
      return false;
    }
    final old = objects(before['items']);
    final ids = old.map((row) => row['id']).toSet();
    return old.isNotEmpty &&
        old.length == items.length &&
        old.asMap().entries.every((e) {
          final row = items[e.key];
          final prior = e.value;
          return !ids.contains(row['id']) &&
              prior['position'] == row['position'] &&
              prior['trackNumber'] == row['trackNumber'] &&
              _matches(prior, row);
        });
  }

  static const firstSongs = 'ui:first-songs';
  static const searchSongs = 'ui:search-songs';

  // The host holds a proof of the first Downloaded Songs page and can
  // revisit it without walking back through every intervening viewport.
  bool canReturnToSongs(int index) {
    if (!assisted ||
        !fromBeginning ||
        page < 3 ||
        index >= _start ||
        !canReturn ||
        // All songs issues a new unfiltered section. The native bridges
        // retain its search request as the parent, even after clearing.
        (parent.isNotEmpty &&
            !(parent == searchSongs &&
                _first['appleSongSearch'] == true &&
                _first['appleSongQuery'] == null)) ||
        frame['appleFirstSongs'] != true ||
        frame['appleSongQuery'] != null ||
        frame['scopeSource'] != Remote.appleMusic ||
        _first['scopeSource'] != Remote.appleMusic ||
        _first['scopeEpoch'] != frame['scopeEpoch'] ||
        _first['title'] != 'Songs' ||
        _first['appleSection'] != 'Songs' ||
        _first['appleLayout'] != 'tracks' ||
        _first['nextPage'] != 1 ||
        !_sameCollection(_first)) {
      return false;
    }
    final first = objects(_first['items']);
    final keys = <String>{};
    final key = RegExp(r'^[0-9a-f]{32}$');
    // Reopening costs about two ordinary page reads. Keep using Previous
    // for nearby rows, and only retrace a known, positioned prefix.
    final inFirst = index < first.length;
    return first.length >= 2 &&
        (inFirst ||
            (index * 2 + first.length < _start &&
                rows.take(index + 1).every((row) => row['position'] is int))) &&
        first.every(
          (row) =>
              row['playable'] == true &&
              row['browsable'] == false &&
              row['position'] is int &&
              textValue(row['title']).trim().isNotEmpty &&
              key.hasMatch(textValue(row['rowKey'])) &&
              keys.add(row['rowKey']),
        );
  }

  static const songWalkPrefix = 'ui:songs-toward:';
  int _walkLimit = 0;

  bool canContinueSongs(int index) =>
      index < _walkLimit &&
      walkParent(index) != null &&
      rows.take(index + 1).every((row) => row['position'] is int);

  // Only a checked return to the beginning can offer a shorter forward
  // lookup. The position is a stopping point for reads, never a play ID.
  String? walkParent(int index) {
    if (frame['appleSongWalk'] != true ||
        page >= 10000 ||
        index < end ||
        _live.isEmpty) {
      return null;
    }
    final target = rows[index]['position'];
    final current = _live.last['position'];
    if (target is! int ||
        current is! int ||
        target <= current ||
        target > 999999 ||
        _positions[target] != index) {
      return null;
    }
    return '$songWalkPrefix$target';
  }

  // Check every intermediate screen before adopting the final controls.
  // There can be overlap but no gap, reorder, stalled read or new row.
  bool _acceptWalk(Json next, List<Json> items, int index, String parent) {
    final trail = next['appleSongTrail'];
    if (next['requestedParent'] != parent ||
        trail is! List ||
        trail.length > 2 ||
        next['page'] != page + 1 + trail.length ||
        items.length < 2) {
      return false;
    }
    var left = _start;
    var right = end;
    for (final screen in trail) {
      if (screen is! List || screen.length < 2 || screen.length > 50) {
        return false;
      }
      final first = screen.first;
      if (first is! List || first.length != 2 || first[0] is! int) return false;
      final start = _positions[first[0]];
      if (start == null ||
          start < left ||
          start > right ||
          start + screen.length <= right ||
          start + screen.length > index) {
        return false;
      }
      for (var i = 0; i < screen.length; i++) {
        final pair = screen[i];
        final row = rows[start + i];
        if (pair is! List ||
            pair.length != 2 ||
            pair[0] is! int ||
            pair[0] != row['position'] ||
            pair[1] != row['rowKey'] ||
            row['playable'] != true ||
            row['browsable'] != false) {
          return false;
        }
      }
      left = start;
      right = start + screen.length;
    }
    final start = _positions[items.first['position']];
    if (start == null ||
        start < left ||
        start > right ||
        start + items.length <= right ||
        start + items.length > rows.length ||
        (next['appleSongWalk'] == true) != (start + items.length <= index) ||
        !_agrees(start, items) ||
        items.asMap().entries.any(
          (e) =>
              e.value['position'] == null ||
              e.value['position'] != rows[start + e.key]['position'],
        )) {
      return false;
    }
    _start = start;
    _live = items;
    frame = next;
    return true;
  }

  bool returnToSongs(Json next, _SongReturn lookup, bool forward) {
    if ((forward ? lookup.index < end : !canReturnToSongs(lookup.index)) ||
        !_sameCollection(next) ||
        next['scopeSource'] != Remote.appleMusic ||
        next['scopeEpoch'] != _first['scopeEpoch'] ||
        next['viewRevision'] != null ||
        next['albumTracks'] != _first['albumTracks'] ||
        next['nextPage'] == null ||
        next['atEnd'] == true) {
      return false;
    }
    final items = objects(next['items']);
    if (items.isEmpty || !lookup.fresh(next, items, forward)) return false;
    final walk = forward ? walkParent(lookup.index) : null;
    if (walk != null) return _acceptWalk(next, items, lookup.index, walk);
    if (next.containsKey('appleSongTrail')) return false;
    if (forward) {
      // These are already displayed rows. Do not bridge a gap, extend the
      // list, or fall back to title matching if an index disappears.
      final start = _positions[items.first['position']];
      if (start == null ||
          start > end ||
          start + items.length > rows.length ||
          items.asMap().entries.any(
            (e) =>
                e.value['position'] == null ||
                e.value['position'] != rows[start + e.key]['position'],
          )) {
        return false;
      }
      return move(next, true);
    }
    if (next['requestedParent'] != firstSongs ||
        !_samePage(_first, next, items)) {
      return false;
    }
    _walkLimit = _start;
    _start = 0;
    _live = items;
    frame = next;
    return true;
  }

  // A header button is never a song or a queue setting. Keep the layout
  // from the opening page, but use only this live page's paired actions.
  static bool _playlistPair(Json page) {
    if (page['uiAssisted'] != true ||
        page['scopeSource'] != Remote.appleMusic ||
        textValue(page['scopeEpoch']).isEmpty ||
        page['appleLayout'] != 'tracks' ||
        page['appleSection'] != null ||
        page['albumTracks'] == true ||
        page['appleSongQuery'] != null ||
        page['appleSongSearch'] == true ||
        page['atEnd'] == true ||
        textValue(page['title']).trim().isEmpty ||
        textValue(page['backId']).isEmpty) {
      return false;
    }
    final tracks = objects(page['items']);
    if (tracks.length < 2 ||
        tracks.any(
          (row) => row['playable'] != true || row['browsable'] != false,
        )) {
      return false;
    }
    final used = {
      page['parent'],
      page['backId'],
      page['previousId'],
      page['requestedParent'],
      checkPlaylist,
      'ui:current',
      ...tracks.map((row) => row['id']),
    };
    for (final button in PlaylistAction.values) {
      final id = textValue(page[button.key]);
      if (!_controlId(id) ||
          id.length < 10 ||
          id.length > 128 ||
          !used.add(id)) {
        return false;
      }
    }
    return true;
  }

  bool get playlist => fromBeginning && assisted && _playlistPair(_first);

  bool get livePlaylist =>
      playlist &&
      !expired &&
      _start == 0 &&
      _first['scopeEpoch'] == frame['scopeEpoch'] &&
      ((page == 0 && !canReturn) || _completePlaylist) &&
      _playlistPair(frame) &&
      (identical(frame, _first) ||
          PlaylistAction.values.every(
            (action) =>
                !PlaylistAction.values.any(
                  (old) => _first[old.key] == frame[action.key],
                ) &&
                !_retiredPlaylistIds.contains(frame[action.key]),
          ));

  // A normal scroll may lose the header. Renewal and a checked read of
  // the same page must exchange the entire pair along with all row IDs.
  bool _replacedButtons(Json next) {
    if (!PlaylistAction.values.any(
      (b) => frame.containsKey(b.key) || next.containsKey(b.key),
    )) {
      return true;
    }
    if (!_playlistPair(frame) || !_playlistPair(next)) return false;
    final old = {
      frame['parent'],
      frame['previousId'],
      frame['backId'],
      ..._live.map((row) => row['id']),
      ..._retiredPlaylistIds,
      for (final b in PlaylistAction.values) ...[frame[b.key], _first[b.key]],
    };
    return PlaylistAction.values.every((b) => !old.contains(next[b.key]));
  }

  static const checkPlaylist = 'ui:check-playlist';
  // The displayed rows may start on page zero. Remember the pre-play
  // controls of the whole live page as forbidden IDs, never as actions.
  Set<Object?> _retiredPlaylistIds = const {};

  // A short playlist can fit in its entirety after one extra read. In that
  // case the live controls include Previous instead of a forward action.
  bool get _completePlaylist =>
      page == 1 &&
      canReturn &&
      frame['parent'] == 'ui:current' &&
      frame['nextPage'] == null &&
      _first['applePlaylistReturn'] == true &&
      _first['nextPage'] == 1 &&
      _first['scopeEpoch'] == frame['scopeEpoch'] &&
      _first['scopeSource'] == Remote.appleMusic &&
      _live.length == rows.length &&
      _live.length > objects(_first['items']).length;

  // Only a newly loaded full page can advertise an initial check. A
  // player without this hint still checks a playlist after playback.
  bool get _firstPlaylistRead =>
      _completePlaylist &&
      frame['applePlaylistFirstRead'] == true &&
      frame['viewRevision'] == null &&
      frame['requestedParent'] == _first['parent'] &&
      frame['revision'] != _first['revision'] &&
      _first['collectionId'] == frame['collectionId'] &&
      _first['appleLayout'] == 'tracks' &&
      _first['appleSection'] == null;

  bool get _renewedPlaylist =>
      textValue(frame['viewRevision']).isNotEmpty &&
      frame['viewRevision'] != frame['revision'];

  // The native bridge retains the old rows for display only. Until this
  // check succeeds the sole permitted continuation is a fresh playlist read.
  String? _checkToken;
  bool get checkOnly => _checkToken != null;

  static final _checkRevision = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  bool acceptCheck(Json next) {
    final token = next['playlistCheckRevision'];
    if (expired ||
        token is! String ||
        !_checkRevision.hasMatch(token) ||
        token == frame['revision'] ||
        token == frame['viewRevision'] ||
        next['invalidated'] == true ||
        next['scopeSource'] != Remote.appleMusic ||
        next['scopeEpoch'] != frame['scopeEpoch'] ||
        next['applePlaylistReturn'] != true ||
        frame['applePlaylistReturn'] != true ||
        !livePlaylist ||
        !_playlistPair(next) ||
        !sameFrame(next)) {
      return false;
    }
    if (checkOnly) return _checkToken == token;
    _checkToken = token;
    gesture = Object();
    return canCheckPlaylist;
  }

  bool get canCheckPlaylist =>
      assisted &&
      fromBeginning &&
      !expired &&
      _start == 0 &&
      ((page == 0 && !canReturn && frame['nextPage'] == 1) ||
          _completePlaylist) &&
      frame['scopeSource'] == Remote.appleMusic &&
      frame['applePlaylistReturn'] == true &&
      frame['appleLayout'] == 'tracks' &&
      frame['appleSection'] == null &&
      frame['albumTracks'] != true &&
      frame['atEnd'] != true &&
      (checkOnly || _firstPlaylistRead || _renewedPlaylist) &&
      textValue(frame['backId']).isNotEmpty &&
      _live.length >= 2 &&
      _live.asMap().entries.every(
        (entry) =>
            entry.value['position'] == entry.key + 1 &&
            entry.value['playable'] == true &&
            entry.value['browsable'] == false,
      );

  static const firstPlaylist = 'ui:first-playlist';

  // A request for the opening songs or buttons can skip intermediate
  // scrolls only with a live proof from the original Downloaded playlist.
  bool canReturnToPlaylist(int index) {
    if (!playlist ||
        expired ||
        index < 0 ||
        index >= _start ||
        page < 2 ||
        !canReturn ||
        _first['applePlaylistReturn'] != true ||
        _first['nextPage'] != 1 ||
        frame['appleFirstPlaylist'] != true ||
        frame['scopeSource'] != Remote.appleMusic ||
        frame['scopeEpoch'] != _first['scopeEpoch'] ||
        frame['atEnd'] == true ||
        frame['albumTracks'] == true ||
        frame['appleSongSearch'] == true ||
        PlaylistAction.values.any((action) => frame.containsKey(action.key)) ||
        !_sameCollection(_first)) {
      return false;
    }
    final first = objects(_first['items']);
    final keys = <String>{};
    final key = RegExp(r'^[0-9a-f]{32}$');
    return index < first.length &&
        first.asMap().entries.every(
          (e) =>
              e.value['position'] == e.key + 1 &&
              key.hasMatch(textValue(e.value['rowKey'])) &&
              keys.add(e.value['rowKey']),
        );
  }

  static bool _controlId(Object? id) =>
      id is String &&
      id.startsWith('ui:') &&
      id != 'ui:current' &&
      id != checkPlaylist &&
      id != firstPlaylist &&
      id != firstSongs &&
      id != searchSongs &&
      !id.startsWith(songWalkPrefix);

  bool refreshPlaylist(Json next, {int? returnIndex}) {
    final returning = returnIndex != null;
    if (!_sameCollection(next) ||
        next.containsKey('playlistCheckRevision') ||
        next['revision'] == _checkToken ||
        next['applePlaylistReturn'] != true ||
        next['applePlaylistFirstRead'] == true ||
        next['appleFirstPlaylist'] == true ||
        next['viewRevision'] != null ||
        next['revision'] == frame['revision'] ||
        next['revision'] == frame['viewRevision'] ||
        next['revision'] == _first['revision']) {
      return false;
    }
    if (returning) {
      if (!canReturnToPlaylist(returnIndex) ||
          next['requestedParent'] != firstPlaylist ||
          !_playlistPair(next)) {
        return false;
      }
    } else if (!canCheckPlaylist ||
        next['requestedParent'] != checkPlaylist ||
        !_replacedButtons(next)) {
      return false;
    }
    final items = objects(next['items']);
    final before = returning ? _first : frame;
    if (!_samePage(before, next, items) ||
        (before['page'] == 1 && next['parent'] != 'ui:current')) {
      return false;
    }
    final used = {
      frame['parent'],
      frame['backId'],
      frame['previousId'],
      frame['viewParent'],
      ..._retiredPlaylistIds,
      for (final b in PlaylistAction.values) ...[frame[b.key], _first[b.key]],
      _first['parent'],
      _first['backId'],
      ...rows.map((row) => row['id']),
      ..._live.map((row) => row['id']),
    };
    final fresh = [
      if (before['page'] == 1) next['previousId'] else next['parent'],
      next['backId'],
      for (final b in PlaylistAction.values)
        if (next.containsKey(b.key)) next[b.key],
      ...items.map((row) => row['id']),
    ];
    if (fresh.any((id) => !_controlId(id) || !used.add(id))) return false;
    _checkToken = null;
    _start = 0;
    frame = next;
    _live = items;
    return true;
  }

  // Both bridges keep the last completed direct page across short outages.
  // Check that anchor on every retry, even before control is restored.
  bool matchesMusicPage(Json next, String epoch) =>
      !assisted &&
      !expired &&
      fromBeginning &&
      !checkOnly &&
      next['musicFolder'] == true &&
      next['loading'] != true &&
      !next.containsKey('playlistCheckRevision') &&
      _first['scopeSource'] == Remote.mango &&
      _first['scopeEpoch'] == epoch &&
      next['scopeSource'] == Remote.mango &&
      next['scopeEpoch'] == epoch &&
      next['revision'] == epoch &&
      eligible(next) &&
      sameFrame(next);

  bool sameFrame(Json next) {
    if (next['revision'] != frame['revision'] ||
        next['page'] != page ||
        next['parent'] != frame['parent'] ||
        next['requestedParent'] != frame['requestedParent'] ||
        next['collectionId'] != frame['collectionId'] ||
        next['total'] != frame['total'] ||
        next['title'] != frame['title'] ||
        next['appleSection'] != frame['appleSection'] ||
        next['appleLayout'] != frame['appleLayout'] ||
        next['appleSongQuery'] != frame['appleSongQuery'] ||
        next['musicFolder'] != frame['musicFolder'] ||
        next['uiAssisted'] != frame['uiAssisted'] ||
        next['backId'] != frame['backId'] ||
        next['nextPage'] != frame['nextPage'] ||
        next['previousId'] != frame['previousId'] ||
        PlaylistAction.values.any((b) => next[b.key] != frame[b.key]) ||
        next['continuous'] != true) {
      return false;
    }
    final items = objects(next['items']);
    return items.length == _live.length &&
        items.asMap().entries.every(
          (e) =>
              e.value['id'] == _live[e.key]['id'] &&
              e.value['position'] == _live[e.key]['position'] &&
              _matches(e.value, _live[e.key]),
        );
  }

  // The native bridge binds a renewal to a single successful PLAY_ITEM.
  // Recheck the ordered labels and keys before using the replacement IDs.
  bool renew(Json next) {
    if (!assisted ||
        checkOnly ||
        next.containsKey('playlistCheckRevision') ||
        expired ||
        !_sameCollection(next) ||
        next['page'] != page ||
        !_replacedButtons(next) ||
        next['revision'] == frame['revision'] ||
        next['viewRevision'] != (frame['viewRevision'] ?? frame['revision'])) {
      return false;
    }
    final items = objects(next['items']);
    if (items.length != _live.length ||
        items.asMap().entries.any(
          (e) =>
              !_matches(_live[e.key], e.value) ||
              _live[e.key]['position'] != e.value['position'],
        )) {
      return false;
    }
    if (frame['applePlaylistReturn'] == true) {
      _retiredPlaylistIds = {
        for (final b in PlaylistAction.values) frame[b.key],
        frame['parent'],
        frame['backId'],
        frame['previousId'],
        ..._live.map((row) => row['id']),
      };
    }
    gesture = Object();
    frame = next;
    _live = items;
    return true;
  }

  void _recordPositions(int start, List<Json> items) {
    for (var i = 0; i < items.length; ++i) {
      final p = items[i]['position'];
      if (p is int) {
        _positions[p] = start + i;
        _at[start + i] = p;
      }
    }
  }

  bool _agrees(int start, List<Json> items) {
    if (start < 0 || start > rows.length) return false;
    for (var i = 0; i < items.length; ++i) {
      final index = start + i;
      final p = items[i]['position'];
      if (p is int &&
          ((_at[index] != null && _at[index] != p) ||
              (_positions[p] != null && _positions[p] != index))) {
        return false;
      }
      if (index < rows.length && !_matches(rows[index], items[i])) return false;
    }
    return true;
  }

  /// Backward scroll distances can vary with collapsing headers. Match a whole
  /// ordered viewport, or the exact intersection at an extending right edge.
  /// Never identify a track by a title alone or collapse repeats inside a page.
  int? _align(List<Json> items, bool forward) {
    if (rows.isEmpty || items.isEmpty) return null;
    final anchors = <int>{};
    for (var i = 0; i < items.length; ++i) {
      final p = items[i]['position'];
      if (p is int && _positions[p] != null) anchors.add(_positions[p]! - i);
    }
    if (anchors.length > 1) return null;
    final atFrontier = forward && end == rows.length;
    if (anchors.length == 1) {
      final start = anchors.single;
      if (!_agrees(start, items) ||
          (forward ? start < _start : start > _start) ||
          (forward && start + items.length <= end) ||
          (!forward && start == _start && start + items.length >= end)) {
        return null;
      }
      return start;
    }
    // A known, increasing source position disambiguates identical tracks on
    // either side of the boundary. Positions can skip non-music header rows.
    if (atFrontier && items.first['position'] is int && _at[end - 1] != null) {
      return (items.first['position'] as int) > _at[end - 1]! ? end : null;
    }
    final candidates = <int>[];
    final lo = forward ? _start : (_start - 50).clamp(0, _start);
    final hi = forward ? end.clamp(0, rows.length - 1) : _start;
    for (var i = lo; i <= hi; ++i) {
      if (!_agrees(i, items)) continue;
      if (!atFrontier && i + items.length > rows.length) continue;
      if (forward && i + items.length <= end) continue;
      if (!forward && i == _start && i + items.length >= end) continue;
      candidates.add(i);
    }
    if (candidates.length == 1) return candidates.single;
    if (candidates.isEmpty && atFrontier) {
      // If the edge contains the same first identity but the rest changed,
      // appending the whole viewport could duplicate or misidentify that row.
      if (_live.any((old) => _matches(old, items.first))) return null;
      return end;
    }
    return null;
  }

  bool move(Json next, bool forward) {
    if (expired ||
        !_sameCollection(next) ||
        next['page'] !=
            (forward ? frame['nextPage'] : (page - 1).clamp(0, page))) {
      return false;
    }
    if (assisted &&
        (frame['revision'] == next['revision'] ||
            next['requestedParent'] !=
                frame[forward ? 'parent' : 'previousId'])) {
      return false;
    }
    final items = objects(next['items']);
    if (items.isEmpty) {
      if (!forward || next['nextPage'] != null || assisted) return false;
      _exhausted = true;
      frame = next;
      _live = items;
      return true;
    }
    if (assisted && next['atEnd'] == true) {
      if (!forward ||
          end != rows.length ||
          next['nextPage'] != null ||
          _live.length != items.length ||
          !_agrees(_start, items)) {
        return false;
      }
      frame = next;
      _live = items;
      _exhausted = true;
      return true;
    }
    final start = assisted ? _align(items, forward) : rows.length;
    if (start == null || start + items.length > 10000) return false;
    if (next['nextPage'] == null && start + items.length < rows.length) {
      return false;
    }
    final total = frame['total'];
    if (!assisted && total is int) {
      final count = rows.length + items.length;
      if (count > total || (next['nextPage'] == null) != (count == total)) {
        return false;
      }
    }
    if (!assisted) {
      final existing = rows.map((row) => row['id']).toSet();
      if (!forward || items.any((row) => existing.contains(row['id']))) {
        return false;
      }
    }
    final added = items.skip(rows.length - start).toList();
    if (added.isNotEmpty && (!forward || _exhausted)) return false;
    for (var i = 0; i < items.length && start + i < rows.length; i++) {
      if (items[i]['thumbKey'] case final String key) {
        rows[start + i]['thumbKey'] = key;
      }
    }
    rows.addAll(added);
    _start = start;
    _live = items;
    _recordPositions(start, items);
    if (next['nextPage'] == null && end == rows.length) _exhausted = true;
    frame = next;
    return true;
  }
}

/// Only exists for one tap. Reject any control reused by the trip back to
/// Songs, including controls issued during an intermediate forward read.
class _SongReturn {
  _SongReturn(_LibraryRun run, this.index)
    : _seen = {
        run._first['revision'],
        run.frame['revision'],
        run.frame['parent'],
        run.frame['previousId'],
        run.frame['backId'],
        run._first['parent'],
        run._first['backId'],
        ...run.rows.map((row) => row['id']),
        ...run._live.map((row) => row['id']),
      };

  final int index;
  final Set<Object?> _seen;

  bool fresh(Json next, List<Json> items, bool forward) =>
      _seen.add(next['revision']) &&
      [
        next['parent'],
        next['backId'],
        if (forward) next['previousId'],
        ...items.map((row) => row['id']),
      ].every((id) => _LibraryRun._controlId(id) && _seen.add(id));
}

class _PageRead {
  _PageRead(
    this.run,
    this.forward, {
    this.reopen = false,
    this.verifyPlaylist = false,
    this.checkBeforeScroll = false,
    this.playlistReturnIndex,
    this.songReturn,
  });
  final _LibraryRun run;
  final bool forward;
  final bool reopen;
  final bool verifyPlaylist;
  final bool checkBeforeScroll;
  final int? playlistReturnIndex;
  final _SongReturn? songReturn;
  Object? requestGesture;
  Object? replacementGesture;
  final result = Completer<bool>();
  Timer? deadline;
  void finish(bool ok) {
    deadline?.cancel();
    if (!result.isCompleted) result.complete(ok);
  }
}
