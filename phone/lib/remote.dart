import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'playback_progress.dart';
import 'cover_store.dart';
import 'lyrics.dart';
import 'lyric_store.dart';
import 'lyric_lookup.dart';

part 'continuous_library.dart';
part 'music_lyrics.dart';
part 'song_covers.dart';
part 'playlist_covers.dart';

typedef Json = Map<String, dynamic>;
typedef MangoReading = ({String key, int position, bool stale});
typedef DeviceVolume = ({int level, int minimum, int maximum, String token});
Json object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<Json> objects(dynamic value) =>
    value is List ? value.map(object).toList() : [];
String textValue(dynamic value) => value is String ? value : '';

abstract interface class RemoteBridge {
  Stream<dynamic> get events;
  Future<dynamic> call(String method, [Json args = const {}]);
}

class NativeBridge implements RemoteBridge {
  static const _commands = MethodChannel('org.dx340.remote/commands');
  static const _events = EventChannel('org.dx340.remote/events');
  @override
  Stream<dynamic> get events => _events.receiveBroadcastStream();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) =>
      _commands.invokeMethod(method, args);
}

/// Presentation state only. Native code owns BLE, request IDs, epochs and recovery.
class Remote extends ChangeNotifier {
  Remote(this.bridge, {PlaybackProgress? progress, LyricStore? savedLyrics})
    : progress = progress ?? PlaybackProgress(),
      savedLyrics =
          savedLyrics ??
          (bridge is NativeBridge
              ? LyricStore(
                  () async => await bridge.call('lyricDirectory') as String?,
                )
              : null);
  final RemoteBridge bridge;
  final LyricStore? savedLyrics;
  final lyricLookup = LyricLookup();
  String liveLyricKey = '';
  bool get canShareLyrics =>
      _foreground &&
      authorized &&
      !_cancelling &&
      RegExp(r'^[a-f0-9]{64}$').hasMatch(textValue(state['lyricsClockKey'])) &&
      progress.hasCurrentPosition;
  Future<void> stopLiveLyrics() async {
    final token = liveLyricKey;
    if (token.isEmpty) return;
    if (await invoke('stopLiveLyrics', {'key': token}) &&
        liveLyricKey == token) {
      liveLyricKey = '';
      if (!_disposed) notifyListeners();
    }
  }

  bool get musicLyrics =>
      state['source'] == mango &&
      can('canBrowseMusicFolder') &&
      can('canReadMusicLyrics');

  String get musicLyricsKey => _foreground ? _musicFileKey : '';
  bool get _musicAccess =>
      (musicLyrics && can('canBrowse')) ||
      (state['source'] == appleMusic && can('canReadMusicLyrics'));
  String get _musicFileKey {
    final key = textValue(state['musicLyricsKey']);
    return _musicAccess &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(key) &&
            {2, 3}.contains(state['playbackState'])
        ? key
        : '';
  }

  String get panelLyricsKey => _foreground ? _applePanelKey : '';
  String get _applePanelKey {
    final key = textValue(state['lyricsKey']);
    return appleLibrary &&
            can('canBrowse') &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(key)
        ? key
        : '';
  }

  // A matching Music file never authorizes an Apple panel read, or vice versa.
  String get lyricsKey =>
      panelLyricsKey.isNotEmpty ? panelLyricsKey : musicLyricsKey;

  SongQuery get lyricSong => SongQuery(
    textValue(state['title']),
    textValue(state['artist']),
    textValue(state['album']),
    state['duration'] is int ? state['duration'] : 0,
  );
  String? _savedLyricKey;
  String? get _exactLyricKey =>
      lyricSong.storageKey(_coverScope, textValue(state['source']));
  String? get lyricStorageKey => _savedLyricKey ?? _exactLyricKey;

  Future<SavedLyrics?> readSavedLyrics(Object session) async {
    final store = savedLyrics;
    final key = _exactLyricKey;
    if (session != _lyricRequest || store == null || key == null) return null;
    bool current() =>
        !_disposed &&
        session == _lyricRequest &&
        _lyricTrack == lyricViewKey &&
        key == _exactLyricKey;
    final exact = await store.read(key);
    if (!current()) return null;
    if (exact != null) {
      _savedLyricKey = key;
      return exact;
    }
    final alternate = await store.roundedAppleKey(
      lyricSong,
      _coverScope,
      textValue(state['source']),
    );
    if (alternate == null || !current()) return null;
    final saved = await store.read(alternate);
    if (saved == null || !current()) return null;
    _savedLyricKey = alternate;
    return saved;
  }

  // Keep the player’s one-shot lyrics key separate from the phone reader identity. The
  // latter never authorizes an accessibility action or an arbitrary BLE read.
  String get lyricViewKey {
    if (_disposed ||
        !_foreground ||
        !authorized ||
        _cancelling ||
        currentAppUnavailable) {
      return '';
    }
    if (lyricsKey.isNotEmpty) return lyricsKey;
    final name = textValue(state['title']).trim();
    if (name.isEmpty ||
        name == 'No active track' ||
        !SongQuery.valid(name) ||
        textValue(state['source']).isEmpty ||
        textValue(state['sourceEpoch']).isEmpty ||
        !{2, 3}.contains(state['playbackState'])) {
      return '';
    }
    final digest = sha256.convert(
      utf8.encode(
        jsonEncode([
          _coverScope,
          scope,
          name,
          state['artist'],
          state['album'],
          state['duration'],
          state['lyricsClockKey'],
          state['mangoTrackKey'],
          state['appleQueueItem'],
        ]),
      ),
    );
    return 'phone-$digest';
  }

  Object get _lyricIdentity => (_lyricFileIdentity, state['lyricsClockKey']);
  Object get _lyricFileIdentity => (
    _coverScope,
    scope,
    state['title'],
    state['artist'],
    state['album'],
    state['duration'],
    state['lyricsKey'],
    // A picker can cover the app. Detect even a temporary change of file
    // or permission while it is away, without permitting background reads.
    _applePanelKey,
    _musicAccess,
    _musicFileKey,
    can('canChooseMusicLyrics'),
    state['mangoTrackKey'],
    state['appleQueueItem'],
  );
  Object? _lyricRequest;
  bool _requestedPanel = false;
  Object? get lyricSession => _lyricRequest;
  Object _readerLifetime = Object();
  // Keep enough identity to invalidate a hidden reader on a source,
  // player or permission change. This page cannot authorize a file read.
  bool get lyricReaderHidden => !_foreground;
  Object? get _lyricPage =>
      !_disposed &&
          authorized &&
          !_cancelling &&
          !currentAppUnavailable &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope) &&
          textValue(state['sourceEpoch']).isNotEmpty &&
          {mango, appleMusic}.contains(state['source'])
      ? (_coverScope, scope, _tab, _musicAccess, can('canChooseMusicLyrics'))
      : null;
  Object? get lyricReaderScope {
    final page = _lyricPage;
    return !_foreground || page == null
        ? null
        : (page, _connectionGesture, _readerLifetime);
  }

  bool get _savedReader =>
      !_disposed &&
      hasSavedPlayer &&
      resumeOnOpen &&
      !_cancelling &&
      !_dispatchingConnection &&
      !_dispatchingControl &&
      !controlRequestAvailable;
  Object? get lyricReturnPage => _savedReader ? _lyricPage : null;
  bool get retryingLyricLink =>
      _foreground &&
      _savedReader &&
      !authorized &&
      const {'retrying', 'connecting', 'waiting'}.contains(connectionPhase);
  // Both native clients clear this ID on link loss and issue a new one
  // only when they accept a player state. Cached metadata isn't a receipt.
  String get lyricStateSample => authorized ? _timerSample : '';

  String get lyricClockKey => textValue(state['lyricsClockKey']);
  bool _readingPanel = false;
  Object? _versionRead;
  Object? _filePicker;
  Completer<void>? _pickerResume;
  // Android pauses while Files is in front. Retain only a cancellable
  // request and the song identity, never the source excerpt or search results.
  Future<SavedLyrics?> pickLyricsFile(Object session) async {
    if (_filePicker != null ||
        _lyricRequest != session ||
        !_foreground ||
        !authorized ||
        _cancelling ||
        _readingPanel ||
        _versionRead != null ||
        fetchingLyrics) {
      return null;
    }
    final ticket = _filePicker = Object();
    bool current() => _filePicker == ticket && _lyricRequest == session;
    try {
      // Files can return a platform error before Android resumes the app.
      // Keep the session alive for the same foreground and identity checks
      // on success, rejection and cancellation. Drop native error details.
      Object? bytes;
      var rejected = false;
      try {
        bytes = await bridge.call('pickLyricsFile');
      } catch (_) {
        rejected = true;
      }
      if (!current()) return null;
      if (!_foreground) {
        // A document provider can outlive several foreground transitions.
        // Only a resume after this reply may release the selected words.
        final ready = _pickerResume = Completer<void>();
        try {
          await ready.future.timeout(const Duration(seconds: 15));
        } on TimeoutException {
          if (current()) dismissLyrics();
          return null;
        }
      }
      if (!current()) return null;
      if (!_foreground || _lyricTrack != lyricViewKey) {
        // The reader was interrupted again before it could restore the
        // saved copy. Require a fresh open before accepting another edit.
        dismissLyrics();
        return null;
      }
      if (rejected) throw const FormatException();
      if (bytes == null) return null;
      if (bytes is! Uint8List || bytes.length > LyricDocument.maxBytes) {
        throw const FormatException();
      }
      final document = LyricDocument.parse(utf8.decode(bytes));
      if (document == null) throw const FormatException();
      return SavedLyrics(document, 'import');
    } finally {
      if (_filePicker == ticket) _filePicker = null;
    }
  }

  void _resumePicker() {
    final ready = _pickerResume;
    _pickerResume = null;
    ready?.complete();
  }

  String? _lyricTrack;
  Json? _lyrics;
  Json? get lyrics => _lyricTrack == lyricViewKey ? _lyrics : null;
  bool get fetchingLyrics => _lyricRequest != null && _lyrics == null;
  bool get checkingOfflineLyrics => fetchingLyrics && !_requestedPanel;
  bool get readingPlayerLyrics => _readingPanel || _versionRead != null;
  bool _readingMusicFile = false;
  bool get readingMusicFile => _readingPanel && _readingMusicFile;
  Timer? _lyricRetry;
  Completer<void>? _lyricWait;
  void _endLyricWait() {
    _lyricRetry?.cancel();
    _lyricRetry = null;
    final ready = _lyricWait;
    _lyricWait = null;
    ready?.complete();
  }

  bool get canOpenLyrics =>
      (_tab == 0 ||
          ((_tab == 1 || _tab == 2) &&
              _browsingVolume == null &&
              !savingSection &&
              !readingQueueNames)) &&
      lyricViewKey.isNotEmpty &&
      !busy &&
      !libraryLoading &&
      _lyricRequest == null;
  void dismissLyrics({bool notify = true}) {
    if (_lyricRequest == null) return;
    _endLyricWait();
    _volumeGesture = Object();
    _resumePicker();
    _filePicker = null;
    lyricLookup.cancel();
    if (readingPlayerLyrics) {
      _versionRead = null;
      unawaited(
        bridge.call('cancelLyrics').then<void>((_) {}, onError: (_) {}),
      );
    }
    _readingPanel = false;
    _lyricRequest = null;
    _requestedPanel = false;
    _savedLyricKey = null;
    _lyricTrack = null;
    _lyrics = null;
    if (notify && !_disposed) {
      _checkQueueChange();
      notifyListeners();
    }
  }

  Future<void> requestLyrics(
    String key, {
    bool panelOnly = false,
    bool following = false,
  }) async {
    if (_disposed ||
        !canOpenLyrics ||
        key != lyricViewKey ||
        (panelOnly && (following || panelLyricsKey != key))) {
      return;
    }
    _volumeGesture = Object();
    _cancelQueueUpdate();
    final ticket = Object();
    _lyricRequest = ticket;
    _requestedPanel = panelOnly;
    _savedLyricKey = null;
    _lyricTrack = key;
    notifyListeners();
    bool current() =>
        !_disposed && ticket == _lyricRequest && lyricViewKey == key;
    if (!panelOnly && savedLyrics != null && lyricStorageKey != null) {
      final saved = await readSavedLyrics(ticket);
      if (!current()) return;
      if (saved != null) {
        _lyrics = {'saved': saved};
        notifyListeners();
        return;
      }
    }
    if (!current()) return;
    if (key != lyricsKey || busy || libraryLoading) {
      _lyrics = {'code': 'PHONE_ONLY'};
      notifyListeners();
      return;
    }
    // Only the separate panel button may wake Apple Music. An ordinary
    // Lyrics tap always ends after the saved copy or one local file read.
    final fromMusic = !panelOnly;
    final target = fromMusic ? musicLyricsKey : panelLyricsKey;
    if (target.isEmpty) {
      _lyrics = {'code': 'PHONE_ONLY'};
      notifyListeners();
      return;
    }
    _readingPanel = true;
    _readingMusicFile = fromMusic;
    notifyListeners();
    if (!current() || target != (fromMusic ? musicLyricsKey : panelLyricsKey)) {
      return;
    }
    try {
      // A cancelled file read may still be finishing on the BLE connection.
      // Only retry an explicit busy response to the new song's local read.
      // A previous file may have been making progress at 30 s. Its native
      // deadline is at most 45 s. Allow one attempt beyond it.
      const initialWaits = [350, 700, 1400, 2800];
      final maxRetries = initialWaits.length + 10;
      late Json data;
      for (var attempt = 0; ; attempt++) {
        final raw = await bridge
            .call('lyrics', {'key': target, if (fromMusic) 'musicFile': true})
            .timeout(
              fromMusic ? _musicFileTimeout : const Duration(seconds: 14),
            );
        if (!current()) return;
        data = object(
          raw is String && raw.length < 65536 ? jsonDecode(raw) : raw,
        );
        if (!following ||
            !fromMusic ||
            attempt >= maxRetries ||
            data.length != 1 ||
            !{'UI_BUSY', 'SOURCE_BUSY'}.contains(data['code'])) {
          break;
        }
        final ready = _lyricWait = Completer<void>();
        _lyricRetry = Timer(
          Duration(
            milliseconds: attempt < initialWaits.length
                ? initialWaits[attempt]
                : 4000,
          ),
          _endLyricWait,
        );
        await ready.future;
        if (!current()) return;
        if (target != musicLyricsKey || busy || libraryLoading) break;
      }
      _readingPanel = false;
      final text = textValue(data['text']);
      final credits = textValue(data['credits']);
      final valid =
          data['key'] == target &&
          !data.containsKey('code') &&
          text.trim().isNotEmpty;
      if (fromMusic) {
        // Only a user-owned lyric file may be saved. Apple panel text is
        // always temporary even if its contents resemble timed LRC.
        final localFile = _validMusicText(data, target);
        final doc = localFile ? LyricDocument.parse(text) : null;
        _lyrics = doc != null
            ? {'local': SavedLyrics(doc, 'import')}
            : {'code': textValue(data['code'])};
      } else if (valid &&
          !data.containsKey('format') &&
          utf8.encode(text).length <= 18000 &&
          credits.length <= 512 &&
          data['excerpt'] is bool) {
        _lyrics = {
          'text': text,
          'credits': credits,
          'excerpt': data['excerpt'],
        };
      } else {
        _lyrics = {'code': textValue(data['code'])};
      }
    } catch (error) {
      if (!current()) return;
      if (error is PlatformException && error.code == 'READER_INACTIVE') {
        // Only our bridge knows that the app left the foreground. An
        // EXPIRED_ITEM from the player may refer to a different recording.
        _lyrics = {'interruptedOffline': fromMusic};
      } else {
        unawaited(
          bridge.call('cancelLyrics').then<void>((_) {}, onError: (_) {}),
        );
        _lyrics = {'code': 'SOURCE_TIMEOUT'};
      }
    }
    if (panelOnly && _lyrics != null) _lyrics!['fromPanel'] = true;
    _readingPanel = false;
    notifyListeners();
  }

  late final covers = CoverStore(
    () async => await bridge.call('coverCacheDirectory') as String?,
    previousDirectory: bridge is NativeBridge
        ? () async => await bridge.call('previousCoverDirectory') as String?
        : null,
  );
  String? _thumbRevision;
  _PreviewPages? _previewPages;
  _SongCoverSearch? _coverSearch;
  _CoverBatch? _coverBatchRead;
  void _notifyCoverResult() {
    if (!_disposed) notifyListeners();
  }

  String? _lastClear;
  Future<void>? _saving;
  String? get coverNotice => _lastClear;
  String get savedCovers => switch (covers.savedCount) {
    0 => 'No previews saved yet',
    1 => '1 preview saved on this phone',
    final n => '$n previews saved on this phone',
  };
  bool get temporaryCovers => _saving == null && covers.hasTemporary;
  bool get appleLibrary =>
      authorized && state['source'] == appleMusic && can('appleSections');
  static const appleSections = ['Playlists', 'Artists', 'Albums', 'Songs'];
  String get appleSection => textValue(library['appleSection']);
  String _lastSection = 'Playlists';
  String get recoverySection =>
      appleSections.contains(appleSection) ? appleSection : _lastSection;
  // A reconnect can leave an expired detail page, or no page if the
  // bridges discarded a loading frame. Remember the section for a button
  // only, never a search term, row, parent, gesture or command to replay.
  ({String player, String scope, String? revision, String section})?
  _interruptedSection;

  void _rememberInterruptedSection() {
    if (!_foreground ||
        _tab != 1 ||
        _cancelling ||
        !appleLibrary ||
        textValue(state['sourceEpoch']).isEmpty ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope)) {
      return;
    }
    final reading = appending || library['loading'] == true;
    final revision = textValue(library['revision']);
    if (reading) {
      // A page extension retains its verified rows while the native bridge
      // is busy. A new section or a search has only the loading flag.
      if ((!_libraryIntent && !locating) ||
          (!appending && library.length != 1) ||
          caps['browseMode'] != 'ui-assisted' ||
          !canWake ||
          !assistedReady ||
          libraryInvalidated ||
          mutationPending) {
        return;
      }
    } else if (appleSection.isNotEmpty ||
        library['uiAssisted'] != true ||
        revision.isEmpty) {
      return;
    }
    _interruptedSection = (
      player: _coverScope,
      scope: scope,
      revision: reading ? null : revision,
      section: recoverySection,
    );
  }

  void _resetSection(Json incoming) {
    _lastSection = 'Playlists';
    final previous = _interruptedSection;
    if (previous == null) return;
    _interruptedSection = null;
    if (_cancelling || previous.scope != scope) return;
    if (previous.revision == null) {
      if (incoming.isNotEmpty || mutationPending) return;
    } else if (incoming['revision'] != previous.revision ||
        incoming['uiAssisted'] != true ||
        incoming['invalidated'] != true ||
        textValue(incoming['appleSection']).isNotEmpty) {
      return;
    }
    if (authorized) {
      if (appleLibrary &&
          can('canBrowse') &&
          previous.player == _coverScope &&
          (previous.revision != null || (canWake && assistedReady))) {
        _lastSection = previous.section;
      }
    } else if (const {
      'retrying',
      'connecting',
      'waiting',
      'searching',
    }.contains(connectionPhase)) {
      _interruptedSection = previous;
    }
  }

  String get appleLayout => textValue(library['appleLayout']);
  String get _coverScope => authorized && !_cancelling
      ? textValue(connectionSetup['coverScope'])
      : '';
  bool get _previews =>
      appleLibrary && can('canReadCovers') && _coverScope.isNotEmpty;
  Uint8List? _rowCover(String slot, String key, {bool header = false}) {
    if (!_previews) return null;
    final tile = covers.lookup(_coverScope, key, slot: slot);
    if (!header && key.isNotEmpty && tile != null) return tile;
    // A referenced list JPEG can be gone while its exact header remains.
    // detailSlot includes both the row identity and the claimed image hash.
    return covers.lookup(
          _coverScope,
          '',
          slot: covers.detailSlot(_coverScope, slot, key),
        ) ??
        tile;
  }

  // The native bridges echo the parent used to open a collection. The
  // original parent lives on the run while page requests use scroll IDs.
  bool get _matchesCollection {
    final context = _collectionCover;
    final run = _run;
    if (context == null ||
        run == null ||
        !run.assisted ||
        appleLayout != 'tracks' ||
        appleSection.isNotEmpty ||
        context['title'] != library['title']) {
      return false;
    }
    return context['collectionId'] != null
        ? context['collectionId'] == library['collectionId']
        : run.parent.isNotEmpty && context['id'] == run.parent;
  }

  String _previewSlot(Json row) {
    if (appleSection == 'Songs' && songQuery.isNotEmpty) return '';
    if ((appleSection == 'Playlists' || appleSection == 'Songs') &&
        row['position'] == null) {
      return _previewPages?.slot(_run, row) ?? '';
    }
    if (appleSection.isNotEmpty) return CoverStore.slot(appleSection, row);
    if (!_matchesCollection ||
        _collectionCover?['section'] != 'Playlists' ||
        library['albumTracks'] == true) {
      return '';
    }
    final parent = textValue(_collectionCover?['slot']);
    if (row['position'] == null) {
      return _run?.playlistPreviews?.slot(parent, row) ?? '';
    }
    return CoverStore.playlistTrackSlot(parent, row);
  }

  Uint8List? thumbnail(Json row) {
    final key = textValue(row['thumbKey']);
    final saved = _rowCover(_previewSlot(row), key);
    if (saved != null ||
        key.isNotEmpty ||
        !_previews ||
        !identical(row, _playingRow) ||
        _playingKey != lyricsKey ||
        libraryInvalidated ||
        !assistedReady ||
        _playingArtKey == null ||
        _playingArtKey != state['artworkKey']) {
      return saved;
    }
    return _playbackArt;
  }

  bool get expectCollectionCover =>
      _previews &&
      _matchesCollection &&
      (textValue(_collectionCover!['thumbKey']).isNotEmpty ||
          textValue(_collectionCover!['headerKey']).isNotEmpty);
  bool get fromBeginning => _run?.fromBeginning == true;
  bool get hasPlaylistActions => appleLibrary && _run?.playlist == true;
  PlaylistAction? _playlistTarget;
  bool playlistPending(PlaylistAction action) =>
      _playlistTarget == action ||
      waitingForRow(queue: false, id: textValue(library[action.key]));
  Uint8List? get collectionCover {
    if (!_previews || !_matchesCollection) return null;
    final live = textValue(_collectionCover!['headerKey']);
    if (live.isNotEmpty) return covers.lookup(_coverScope, live);
    return _rowCover(
      textValue(_collectionCover!['slot']),
      textValue(_collectionCover!['thumbKey']),
      header: true,
    );
  }

  Json? _collectionCover;

  // A renewed frame proves the exact album row was dispatched. Wait for
  // matching playback metadata before showing its cover during the transfer.
  String? _albumSelection;

  // The sticky toolbar can cover a song's thumbnail on a scrolled playlist.
  // Lend the verified Now Playing image to this exact on-screen row only.
  // Never persist a mapping, infer a sibling's art or request another image.
  Json? _playingRow;
  String? _playingKey;
  String? _playingArtKey;
  String? _playingAlbum;
  String? _beforeSelection;
  String? _selectionSample;
  final _artWait = Stopwatch();

  void _clearSelectionArt() {
    _albumSelection = null;
    _playingRow = null;
    _playingKey = null;
    _playingArtKey = null;
    _playingAlbum = null;
    _beforeSelection = null;
    _selectionSample = null;
    _artWait.stop();
  }

  bool _matchesPlaying(Json row) =>
      appleLibrary &&
      lyricsKey.isNotEmpty &&
      row['title'] == state['title'] &&
      row['subtitle'] == state['artist'] &&
      textValue(row['title']).trim().isNotEmpty &&
      textValue(row['subtitle']).trim().isNotEmpty &&
      textValue(state['album']).trim().isNotEmpty &&
      ((state['playbackState'] == 3 && state['playing'] == true) ||
          (state['playbackState'] == 2 && state['playing'] == false));

  void _renewSelectionArt(_LibraryRun run) {
    _albumSelection = _renewedAlbumTrack();
    _playingRow = null;
    _playingKey = null;
    _playingArtKey = null;
    _playingAlbum = null;
    _selectionSample = null;
    _artWait.stop();
    final selected = _selection;
    if (selected == null ||
        selected.queue ||
        selected.revision != library['revision'] ||
        !_previews ||
        _beforeSelection == null ||
        (library.containsKey('scopeSource') &&
            library['scopeSource'] != appleMusic) ||
        (library.containsKey('scopeEpoch') &&
            library['scopeEpoch'] != state['sourceEpoch']) ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope) ||
        !assistedReady ||
        libraryInvalidated ||
        library['albumTracks'] == true ||
        appleLayout != 'tracks' ||
        !(appleSection == 'Songs' ||
            (_matchesCollection &&
                _collectionCover?['section'] == 'Playlists'))) {
      return;
    }
    final items = objects(library['items']);
    final i = items.indexWhere((row) => row['id'] == selected.id);
    if (i < 0) return;
    // renew() has matched every old item against the new, ordered viewport.
    // Only the live ID's offset selects a row, even for duplicate song titles.
    final row = run.rows[run._start + i];
    if (!_LibraryRun._matches(row, items[i]) ||
        row['playable'] != true ||
        row['browsable'] != false ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(textValue(row['rowKey']))) {
      return;
    }
    _playingRow = row;
    _artWait
      ..reset()
      ..start();
  }

  // A PLAY_ITEM reply contains fresh row IDs. The corresponding metadata
  // can follow in the native bridge's next state sample. Never send a read
  // from here, or bind a different song arriving later.
  void _matchRowArt(String sample) {
    final row = _playingRow;
    if (row == null) return;
    if (_playingKey == null) {
      if (_artWait.elapsedMilliseconds > 5000 || !_foreground) {
        _clearSelectionArt();
        return;
      }
      if (lyricsKey == _beforeSelection || lyricsKey.isEmpty) {
        if (sample.isNotEmpty &&
            (_selectionSample == null || _selectionSample == sample)) {
          _selectionSample = sample;
          return;
        }
      } else if (state['playing'] == true && _matchesPlaying(row)) {
        _playingKey = lyricsKey;
        _playingAlbum = textValue(state['album']);
      }
    }
    if (_playingKey == lyricsKey &&
        _playingAlbum == state['album'] &&
        _matchesPlaying(row)) {
      // Apple Music can publish the song first and its image later. Only
      // accept the first valid hash during this same short selection window.
      final key = state['artworkKey'];
      if (_playingArtKey == null && _artWait.elapsedMilliseconds <= 5000) {
        if (key == null || key == '') return;
        if (key is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
          _playingArtKey = key;
          _artWait.stop();
        }
      }
      if (_playingArtKey != null && _playingArtKey == key) return;
    }
    _clearSelectionArt();
  }

  Object? get songDetailsIdentity =>
      !_foreground ||
          _tab != 0 ||
          !authorized ||
          _cancelling ||
          textValue(state['title']).isEmpty
      ? null
      : (_coverScope, scope, state['title'], state['artist'], state['album']);

  Object? get artworkIdentity => !_foreground || _tab != 0 || artwork == null
      ? null
      : (
          _coverScope,
          scope,
          state['artworkKey'],
          state['title'],
          state['artist'],
          state['album'],
          state['lyricsKey'],
        );

  Uint8List? get artwork {
    if (!authorized || _cancelling) return null;
    if (_playbackArt != null) return _playbackArt;
    final row = _playingRow;
    if (row != null &&
        _previews &&
        !libraryInvalidated &&
        assistedReady &&
        _playingKey == lyricsKey &&
        _playingAlbum == state['album'] &&
        _matchesPlaying(row) &&
        (_playingArtKey != null || _artWait.elapsedMilliseconds <= 5000)) {
      return _rowCover(_previewSlot(row), textValue(row['thumbKey']));
    }
    final context = _collectionCover;
    if (_albumSelection == null ||
        !_previews ||
        libraryInvalidated ||
        !assistedReady ||
        !_matchesCollection ||
        context == null ||
        context['section'] != 'Albums' ||
        library['albumTracks'] != true ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(textValue(state['artworkKey'])) ||
        _albumSelection != state['title'] ||
        context['title'] != state['album'] ||
        context['artist'] != state['artist'] ||
        !{2, 3}.contains(state['playbackState'])) {
      return null;
    }
    return collectionCover;
  }

  String? _renewedAlbumTrack() {
    final selected = _selection;
    if (selected == null ||
        selected.queue ||
        selected.revision != library['revision'] ||
        !_previews ||
        !_matchesCollection ||
        library['albumTracks'] != true ||
        _collectionCover?['section'] != 'Albums' ||
        textValue(_collectionCover?['artist']).trim().isEmpty ||
        textValue(library['title']).trim().isEmpty) {
      return null;
    }
    for (final row in objects(library['items'])) {
      if (row['id'] == selected.id && row['playable'] == true) {
        final title = textValue(row['title']);
        return title.trim().isEmpty ? null : title;
      }
    }
    return null;
  }

  void _readCovers(Json frame) {
    if (!_previews ||
        frame['uiAssisted'] != true ||
        !can('canBrowse') ||
        frame['invalidated'] == true ||
        frame['loading'] == true ||
        (frame.containsKey('scopeSource') &&
            frame['scopeSource'] != appleMusic) ||
        (frame.containsKey('scopeEpoch') &&
            frame['scopeEpoch'] != state['sourceEpoch'])) {
      return;
    }
    final revision = textValue(frame['revision']);
    if (revision.isEmpty || revision == _thumbRevision) return;
    _thumbRevision = revision;
    if (_matchesCollection) {
      _collectionCover!['collectionId'] = frame['collectionId'];
    }
    final rows = objects(frame['items']).take(50).toList();
    if (appleSection == 'Playlists' || appleSection == 'Songs') {
      (_previewPages ??= _PreviewPages()).capture(this, rows);
    }
    if (_matchesCollection &&
        _collectionCover?['section'] == 'Playlists' &&
        frame['albumTracks'] != true &&
        frame['scopeSource'] == appleMusic &&
        frame['scopeEpoch'] == state['sourceEpoch'] &&
        textValue(state['sourceEpoch']).isNotEmpty) {
      final run = _run!;
      final parent = textValue(_collectionCover?['slot']);
      if (run.fromBeginning && parent.isNotEmpty) {
        (run.playlistPreviews ??= _PlaylistPreviews(parent)).capture(run);
      }
    }
    for (final row in rows) {
      covers.accept(
        _coverScope,
        textValue(row['thumbKey']),
        textValue(row['thumb']),
        slot: _previewSlot(row),
      );
    }
    final search = _coverSearch;
    _coverSearch = null;
    search?.fill(this, frame, rows);
    final key = textValue(frame['thumbKey']);
    if (key.isNotEmpty && appleSection.isEmpty && appleLayout == 'tracks') {
      final hit = _matchesCollection;
      final slot = hit ? textValue(_collectionCover?['slot']) : '';
      final thumb = hit ? textValue(_collectionCover?['thumbKey']) : '';
      covers.accept(
        _coverScope,
        key,
        textValue(frame['thumb']),
        slot: covers.detailSlot(_coverScope, slot, thumb),
      );
      _collectionCover = {
        'title': frame['title'],
        'collectionId': frame['collectionId'],
        if (hit) 'section': _collectionCover?['section'],
        if (hit) 'playlistPage': _collectionCover?['playlistPage'],
        if (hit) 'artist': _collectionCover?['artist'],
        'thumbKey': thumb,
        'headerKey': key,
        'slot': slot,
      };
    }
    final group = songQuery.isNotEmpty
        ? ''
        : appleSection.isNotEmpty
        ? appleSection
        : _matchesCollection
        ? textValue(_collectionCover?['slot'])
        : '';
    covers.rememberPage(_coverScope, group, page, [
      if (key.isNotEmpty) key,
      for (final row in rows) textValue(row['thumbKey']),
    ]);
    if (covers.length > 0) _lastClear = null;
    if (covers.hasTemporary) {
      final writes = _saving = covers.settled;
      unawaited(
        writes.then((_) {
          if (_disposed || _saving != writes) return;
          _saving = null;
          notifyListeners();
        }),
      );
    }
  }

  Future<void>? _checkingCovers;
  void _checkCovers() {
    if (_disposed || _checkingCovers != null || covers.length == 0) return;
    _checkingCovers = covers.checkSaved().whenComplete(() {
      _checkingCovers = null;
      if (!_disposed && _tab == 3) notifyListeners();
    });
  }

  Future<void> clearCovers() async {
    _endCoverRead();
    _previewPages = null;
    _coverSearch = null;
    _cancelCoverBatch();
    _lastClear = null;
    _clearSelectionArt();
    _collectionCover = null;
    try {
      await covers.clear();
      if (covers.length == 0) _lastClear = 'Saved library covers cleared.';
    } catch (_) {
      _lastClear = 'Couldn’t clear all saved covers.';
    }
    if (!_disposed) notifyListeners();
  }

  Future<bool> _requestBrowse(Json args) {
    if (!_previews) return invoke('browse', args);
    final section = textValue(args['section']);
    final group = args['songQuery'] == ''
        ? 'Songs'
        : section.isNotEmpty
        ? section
        : appleSection.isNotEmpty
        ? appleSection
        : textValue(_collectionCover?['slot']);
    final openingAlbum =
        args['parent'] != null &&
        _collectionCover?['section'] == 'Albums' &&
        args['parent'] == _collectionCover?['id'];
    final continuingAlbum =
        appleLayout == 'tracks' && library['albumTracks'] == true;
    // A repair searches for an unknown picture. Avoid sending up to 96
    // unrelated hashes with each short query. A missed hint simply sends
    // the JPEG again. Returning to the main list still uses its page hints.
    final targeted = findingCovers && textValue(args['songQuery']).isNotEmpty;
    final known = covers.known(
      _coverScope,
      group: group,
      albumTracks:
          section.isEmpty &&
          appleSection.isEmpty &&
          (openingAlbum || continuingAlbum),
      page: args['page'] as int? ?? 0,
    );
    return invoke('browse', {
      ...args,
      'knownCovers': targeted ? known.take(8).toList() : known,
    });
  }

  // A deliberate, bounded read of this section. No child rows are opened
  // and playback controls remain available throughout. The pending page,
  // if any, still belongs to normal browsing after the user stops.
  static const coverPageLimit = 4;
  Object? _coverBatch;
  int _coverPage = 0;
  bool get savingSection => _coverBatch != null;
  int get coverPage => _coverPage;
  bool get _coverSection =>
      !_disposed &&
      _foreground &&
      _tab == 1 &&
      _previews &&
      RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope) &&
      (!library.containsKey('scopeSource') ||
          library['scopeSource'] == appleMusic) &&
      (!library.containsKey('scopeEpoch') ||
          library['scopeEpoch'] == state['sourceEpoch']) &&
      can('canBrowse') &&
      assistedReady &&
      _run?.assisted == true &&
      appleSections.contains(appleSection) &&
      !libraryInvalidated;
  bool get canSaveSection =>
      _coverSection && !savingSection && listHasMore && canNavigateLibrary;

  void _cancelCoverBatch() {
    if (savingSection) _libraryIntent = false;
    _coverBatch = null;
    _coverPage = 0;
  }

  void stopSavingSection() {
    if (!savingSection) return;
    _cancelCoverBatch();
    if (!_disposed) notifyListeners();
  }

  Future<bool> saveSection(Object location) async {
    final run = _run;
    if (run == null || !identical(location, run.location) || !canSaveSection) {
      return false;
    }
    final ticket = _coverBatch = Object();
    final player = _coverScope;
    final section = appleSection;
    bool current() =>
        identical(_coverBatch, ticket) &&
        identical(_run, run) &&
        player == _coverScope &&
        section == appleSection &&
        _coverSection &&
        !busy;
    _libraryIntent = true;
    try {
      for (var i = 1; i <= coverPageLimit && current() && run.hasMore; i++) {
        _coverPage = i;
        // Join an automatic read instead of competing for its scroll ID.
        final read = _reading;
        if (read != null) notifyListeners();
        if (!current()) return false;
        final moved =
            await (read?.result.future ?? _moveList(run, forward: true));
        if (!moved || !current()) return false;
      }
      if (!current()) return false;
      await covers.settled;
      return current();
    } finally {
      if (identical(_coverBatch, ticket)) stopSavingSection();
    }
  }

  // An explicit section request may start Apple Music and create a new
  // session before it returns. Keep only the section name and session scope.
  // Never retain a row, a gesture or an item ID across this boundary.
  ({String from, String player, String section, Stopwatch age})? _startingApple;
  String? _attachedEpoch;
  bool _appleRestartReady = false;

  void _forgetAppleStart() {
    _startingApple = null;
    _attachedEpoch = null;
    _appleRestartReady = false;
  }

  void _checkAppleStart() {
    final start = _startingApple;
    if (start == null) return;
    final epoch = textValue(state['sourceEpoch']);
    if (!_foreground ||
        _tab != 1 ||
        !appleLibrary ||
        !assistedReady ||
        !canWake ||
        !_libraryIntent ||
        busy ||
        start.player != _coverScope ||
        start.age.elapsed >= const Duration(seconds: 12) ||
        epoch.isEmpty ||
        (_attachedEpoch != null && _attachedEpoch != epoch) ||
        libraryInvalidated ||
        library.containsKey('items')) {
      _forgetAppleStart();
      return;
    }
    // A normal state push can precede the terminal BROWSE reply. Wait for
    // that reply and its exact section. A new epoch alone is never a reason
    // to wake the player or issue another read.
    if (epoch == start.from) return;
    _attachedEpoch = epoch;
    final hint = object(state['appleSectionRestart']);
    if (hint.isNotEmpty) {
      if (hint['from'] != start.from || hint['section'] != start.section) {
        _forgetAppleStart();
        return;
      }
      _appleRestartReady = true;
    }
    if (!_appleRestartReady) return;
    if (caps['appleSessionPending'] == true || library.isNotEmpty) {
      _forgetAppleStart();
      return;
    }
    // EventChannel can deliver the terminal reply before MethodChannel
    // finishes the original browse. Hold only the verified section intent.
    // A normal state update may replace the one-reply hint in the meantime.
    if (_dispatchingBrowse) return;
    scheduleMicrotask(() {
      if (_startingApple != start) return;
      _forgetAppleStart();
      if (!_disposed &&
          _foreground &&
          _libraryIntent &&
          _tab == 1 &&
          start.age.elapsed < const Duration(seconds: 12) &&
          appleLibrary &&
          canWake &&
          assistedReady &&
          canNavigateLibrary &&
          library.isEmpty &&
          _coverScope == start.player &&
          state['sourceEpoch'] == epoch) {
        unawaited(openSection(start.section));
      }
    });
  }

  Future<void> openSection(String section) async {
    if (!appleLibrary ||
        !_foreground ||
        _tab != 1 ||
        !appleSections.contains(section) ||
        !can('canBrowse') ||
        !canNavigateLibrary) {
      return;
    }
    if (appending) {
      return _afterPage(section, () => openSection(section));
    }
    _parents.clear();
    _collectionCover = null;
    _lastSection = section;
    await _browse({'section': section});
  }

  // This filter is available only on a live Songs view in Downloaded.
  // Typing still filters locally. A deliberate submit may change the player.
  String get songQuery => textValue(library['appleSongQuery']);
  String get missingCoverQuery => _SongCoverSearch.suggest(this);
  bool get hasSongSearch =>
      appleLibrary &&
      canWake &&
      can('canBrowse') &&
      assistedReady &&
      _run?.assisted == true &&
      _run?.scope == scope &&
      !libraryInvalidated &&
      appleSection == 'Songs' &&
      appleLayout == 'tracks' &&
      library['title'] == 'Songs' &&
      library['appleSongSearch'] == true &&
      library['scopeSource'] == appleMusic &&
      library['scopeEpoch'] == state['sourceEpoch'] &&
      textValue(library['scopeEpoch']).isNotEmpty;

  // A hint only. Returning to a song several screens from either the
  // beginning or the live rows can exhaust the 25-second tap on this player.
  bool preferDownloadSearch(int index) {
    final run = _run;
    if (!hasSongSearch ||
        songQuery.isNotEmpty ||
        run == null ||
        index < 0 ||
        index >= run.rows.length) {
      return false;
    }
    final distance = run._start > index
        ? run._start - index
        : index - run.end + 1;
    final sixScreens = 6 * run._live.length;
    return sixScreens > 0 && index >= sixScreens && distance >= sixScreens;
  }

  // The field may still have focus during a lookup. Even a result that
  // matches both drafts needs a new tap. Never cancel a dispatched Play.
  void editAppleFilter(Object? location, {bool filtering = false}) {
    final run = _run;
    if (_disposed ||
        !_foreground ||
        _tab != 1 ||
        run == null ||
        !identical(run.location, location) ||
        !appleLibrary ||
        libraryInvalidated) {
      return;
    }
    run.gesture = Object();
    _libraryIntent = false;
    final queued = _navigation?.songSearch == true;
    final changed =
        queued ||
        savingSection ||
        locating ||
        listIssue != null ||
        run.filtering != filtering;
    run.filtering = filtering;
    _cancelCoverBatch();
    if (queued) _navigation = null;
    listIssue = null;
    if (locating) {
      final read = _reading;
      final returning =
          read?.songReturn != null && identical(read?.requestGesture, _finding);
      _cancelFind();
      // The request is already on the wire. Only its checked viewport
      // can be used again, never the previous selection.
      if (returning) _finishingSongRead = read;
    }
    if (changed) notifyListeners();
  }

  static bool validSongQuery(String value) =>
      value.length <= 96 &&
      value == value.trim() &&
      !RegExp(
        r'[\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}]',
        unicode: true,
      ).hasMatch(value);

  // A replacement query may wait behind the final read of a canceled
  // lookup. Keep Play disabled until the player supplies checked rows.
  bool get canSearchSongs =>
      hasSongSearch &&
      (canNavigateLibrary ||
          (!_disposed &&
              _finishingSongRead != null &&
              identical(_reading, _finishingSongRead) &&
              !_busyExceptSongRead));

  Future<void> searchSongs(Object location, String value) async {
    final query = value.trim();
    if (!canSearchSongs ||
        !_foreground ||
        _tab != 1 ||
        !identical(listLocation, location) ||
        query == songQuery ||
        !validSongQuery(query)) {
      return;
    }
    if (appending) {
      return _afterPage(
        'Songs',
        () => searchSongs(location, query),
        songSearch: true,
      );
    }
    _parents.clear();
    _collectionCover = null;
    _lastSection = 'Songs';
    await _browse({
      'parent': _LibraryRun.searchSongs,
      'songQuery': query,
    }, _SongCoverSearch.begin(this, query));
  }

  Future<void> _openingPage() =>
      appleLibrary && _tab == 1 ? openSection('Playlists') : root();
  final PlaybackProgress progress;
  final mangoTimer = ValueNotifier<MangoReading?>(null);
  bool _directTimer = false;
  String _timerSample = '';
  Timer? _readingExpiry;

  void _clearTimerReading() {
    _readingExpiry?.cancel();
    _readingExpiry = null;
    mangoTimer.value = null;
  }

  // The native bridges opt in to Mango's visible clock. A missing
  // observation never authorizes showing Android's projected position.
  bool get mirrorsMango =>
      _directTimer &&
      state['source'] == mango &&
      !(state['playbackState'] == 2 && state['playing'] == false);

  bool get _canReadTimer =>
      mirrorsMango &&
      _foreground &&
      authorized &&
      !_cancelling &&
      progress.hasCurrentPosition &&
      _timerSample.isNotEmpty &&
      state['playbackState'] == 3 &&
      state['playing'] == true &&
      textValue(state['sourceEpoch']).isNotEmpty &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(lyricClockKey);

  void _acceptTimer(Map<dynamic, dynamic> event) {
    final position = event['position'];
    final stale = event['stale'];
    // Count time spent assembling the BLE message on both native bridges.
    // Older clients may omit this field.
    final age = event.containsKey('ageMs') ? event['ageMs'] : 0;
    if (!_canReadTimer ||
        age is! int ||
        age < 0 ||
        age >= 3000 ||
        event['bridgeVersion'] != 1 ||
        event['stateSampleId'] != _timerSample ||
        event['key'] != lyricClockKey ||
        stale is! bool ||
        position is! int ||
        position < 0 ||
        position % 1000 != 0 ||
        position > progress.durationMs! ||
        (stale && mangoTimer.value?.position != position)) {
      return;
    }
    _readingExpiry?.cancel();
    final key = lyricClockKey;
    mangoTimer.value = (key: key, position: position, stale: stale);
    if (stale) return;
    // The native deadline includes Bluetooth frame time. Also expire locally
    // if the stream is interrupted, without advancing the displayed value.
    _readingExpiry = Timer(Duration(milliseconds: 3000 - age), () {
      if (!_disposed && _canReadTimer && key == lyricClockKey) {
        mangoTimer.value = (key: key, position: position, stale: true);
      }
    });
    if (progress.reconcileMango(position, ageMs: age)) notifyListeners();
  }

  StreamSubscription<dynamic>? _subscription;
  String status = 'Preparing Bluetooth remote…';
  bool get routineStatus =>
      status == 'Connected to player' ||
      status.startsWith('Library loaded.') ||
      status == 'Queue loaded.' ||
      status == 'Library changed. Browse again or refresh Queue.' ||
      status == 'Loading library…' ||
      status == 'Player state refreshed.' ||
      status == 'Volume updated.' ||
      status == 'Playback state confirmed by source.';
  String? error;
  bool authorized = false;
  bool mutationPending = false;
  bool exportingDiagnostics = false;
  String? diagnosticsNotice;
  String? remoteRelease;
  bool controlRequestAvailable = false;
  bool _dispatchingControl = false;
  bool _cancelling = false;
  Json connectionSetup = {};
  bool _dispatchingConnection = false;
  int _connectionGeneration = 0;
  Object _connectionGesture = Object();
  Object get connectionGesture => _connectionGesture;
  int _nativeEvents = 0;
  String get connectionPhase {
    if (authorized) return 'connected';
    if (controlRequestAvailable) return 'busy';
    if (_dispatchingConnection) return 'preparing';
    final phase = textValue(connectionSetup['phase']);
    // Older bridges stay busy while waiting for the reply. A consumed
    // proposal must never turn into a second Take control action.
    if (phase == 'busy' || _dispatchingControl && phase.isEmpty) {
      return 'switching';
    }
    return phase.isEmpty ? 'idle' : phase;
  }

  bool get connectionInProgress => {
    'preparing',
    'searching',
    'connecting',
    'retrying',
    'waiting',
    'approval',
    'switching',
  }.contains(connectionPhase);
  bool get hasSavedPlayer => connectionSetup['hasSavedPlayer'] == true;
  bool get resumeOnOpen => connectionSetup['resumeOnOpen'] == true;
  String get sourceName {
    final id = state['source'];
    for (final entry in sources) {
      if (entry['id'] == id && textValue(entry['name']).isNotEmpty) {
        return textValue(entry['name']);
      }
    }
    return switch (id) {
      'com.ibasso.music' => 'Mango Player',
      'com.apple.android.music' => 'Apple Music',
      _ => '',
    };
  }

  String get savedPlayerName => textValue(connectionSetup['savedName']).isEmpty
      ? 'player'
      : textValue(connectionSetup['savedName']);
  bool get canRequestControl =>
      controlRequestAvailable && !authorized && !busy && !_dispatchingControl;
  bool _dispatchingMutation = false;

  // A visual receipt for the accepted tap, never a request to send later.
  ({bool queue, String revision, String id})? _selection;
  bool waitingForRow({required bool queue, required String id}) =>
      authorized &&
      !_cancelling &&
      busy &&
      id.isNotEmpty &&
      _selection ==
          (
            queue: queue,
            revision: queue ? queueRevision : textValue(library['revision']),
            id: id,
          );

  bool _disposed = false;
  Json state = {}, library = {};
  List<Json> sources = [], queue = [], devices = [];
  String queueRevision = '';
  Json queuePage = {};
  bool _nativeQueueLoading = false;
  bool _dispatchingQueue = false;
  bool get queueLoading =>
      _nativeQueueLoading || _dispatchingQueue || _queueRead != null;
  bool get appendingQueue => _queueRead != null;
  int get queueOffset => queuePage['offset'] is int ? queuePage['offset'] : 0;
  int? get queueNextOffset =>
      queuePage['nextOffset'] is int ? queuePage['nextOffset'] : null;
  int? get queueTotal => queuePage['total'] is int ? queuePage['total'] : null;
  Uint8List? _playbackArt;
  String? _playbackEncoding;
  final List<(String?, int)> _parents = [];
  static const mango = 'com.ibasso.music';
  static const appleMusic = 'com.apple.android.music';
  ({String target, String player, bool shortcut})? _opening;
  Timer? _openTimer;
  int _openGeneration = 0;
  // A source may be disabled, absent or the sole usable app on a player.
  // Older bridges can omit the catalog entirely. Keep their live controls
  // without inventing a second app or an app-specific shortcut.
  Json? _app(String id) {
    final rows = sources.where((s) => s['id'] == id);
    if (rows.length != 1) return null;
    final app = rows.single;
    if (app['installed'] != true ||
        (app.containsKey('availability') &&
            app['availability'] != 'available')) {
      return null;
    }
    return app;
  }

  bool get currentAppUnavailable {
    final current = state['source'];
    if (current != appleMusic && current != mango) return false;
    if (!sources.any(
      (s) => s.containsKey('installed') || s.containsKey('availability'),
    )) {
      return false;
    }
    return _app(current) == null;
  }

  bool canChooseApp(String id) =>
      authorized &&
      !_cancelling &&
      (id == mango || id == appleMusic) &&
      _app(id) != null;
  List<Json> get availableSources => [
    for (final app in sources)
      if (canChooseApp(textValue(app['id'])) ||
          (app['id'] == state['source'] &&
              !app.containsKey('installed') &&
              !app.containsKey('availability') &&
              !currentAppUnavailable))
        app,
  ];
  Json _appCaps(String id) =>
      state['source'] == id ? caps : object(_app(id)?['capabilities']);
  bool hasLibrary(String id) =>
      canChooseApp(id) &&
      (_appCaps(mango).containsKey('canBrowseMusicFolder') ||
          (id == appleMusic && _appCaps(id)['appleSections'] == true));
  bool get hasLibraryChoices => hasLibrary(mango) || hasLibrary(appleMusic);
  bool get hasMusicFolder =>
      hasLibrary(mango) && _appCaps(mango)['canBrowseMusicFolder'] == true;
  bool get hasMangoCategories =>
      state['source'] == mango &&
      hasMusicFolder &&
      can('canBrowse') &&
      (!caps.containsKey('canBrowseMangoCategories') ||
          can('canBrowseMangoCategories'));
  Object get _appChoices => (
    hasLibrary(mango),
    hasLibrary(appleMusic),
    currentAppUnavailable,
    hasMusicFolder,
    hasMangoCategories,
  );
  bool get musicPage => library['musicFolder'] == true;
  bool get directMusic =>
      state['source'] == mango &&
      caps['browseMode'] == 'direct' &&
      hasMusicFolder &&
      can('canBrowse');
  bool get currentMusicReady => !musicPage || can('canPlayMusicFile');
  bool get canWake => can('canWakeForLibrary');

  // Only advertise a specific destination when the source described it.
  // The source list is a hint. Recheck the live capabilities after switching.
  bool offersShortcut(String target) {
    if (!authorized || _cancelling || _coverScope.isEmpty) return false;
    if (!canChooseApp(target) ||
        (target != state['source'] && !hasLibrary(target))) {
      return false;
    }
    final c = _appCaps(target);
    if (c['canBrowse'] != true) return false;
    return switch (target) {
      mango => c['browseMode'] == 'direct' && c['canBrowseMusicFolder'] == true,
      appleMusic =>
        c['browseMode'] == 'ui-assisted' &&
            c['appleSections'] == true &&
            c['canWakeForLibrary'] == true,
      _ => false,
    };
  }

  // A shortcut is a single, deliberate navigation. Do not use enterTab(1)
  // first: its normal default read could wake the app we're leaving.
  bool openFromPlayer(String target, Object gesture) {
    if (_tab != 0 ||
        !identical(gesture, _playbackGesture) ||
        !_foreground ||
        !canNavigateLibrary ||
        libraryLoading ||
        !offersShortcut(target)) {
      return false;
    }
    restoreTab(1);
    if (state['source'] == target) {
      unawaited(_openShortcut(target));
    } else {
      unawaited(_switchLibrary(target, shortcut: true));
    }
    return true;
  }

  Future<void> _openShortcut(String target) async {
    if (target == appleMusic) {
      // The same checked section is already visible to this controller.
      // restoreTab leaves automatic paging off until the owner scrolls.
      // The Playlists tab within Library still requests a fresh read.
      final run = _run;
      if (run != null &&
          run.scope == scope &&
          run.assisted &&
          run.fromBeginning &&
          run.rows.isNotEmpty &&
          !libraryInvalidated &&
          library['scopeSource'] == appleMusic &&
          library['scopeEpoch'] == state['sourceEpoch'] &&
          textValue(state['sourceEpoch']).isNotEmpty &&
          appleSection == 'Playlists' &&
          appleLayout == 'playlists') {
        return;
      }
      await openSection('Playlists');
    } else {
      // An expired assisted page blocks parent IDs on both native bridges.
      // With Music granted the player's default root is the Music folder.
      await root();
    }
  }

  // An automatic BROWSE may still be scrolling the player when a person
  // taps another section. Serialize just this navigation with that read.
  // Never defer a playback action or carry a request into a new session.
  ({Object ticket, String title, bool songSearch})? _navigation;
  String? get openingDestination => _navigation?.title;
  bool get canNavigateLibrary =>
      !_disposed &&
      !busy &&
      (!libraryLoading || (appending && !libraryInvalidated));

  Future<void> _afterPage(
    String title,
    Future<void> Function() navigate, {
    bool songSearch = false,
  }) async {
    final page = _reading;
    if (page == null ||
        !(songSearch ? canSearchSongs : canNavigateLibrary) ||
        !_foreground ||
        _tab != 1) {
      return;
    }
    _cancelCoverBatch();
    final ticket = Object();
    _navigation = (ticket: ticket, title: title, songSearch: songSearch);
    notifyListeners();
    final accepted = await page.result.future;
    if (_disposed || _navigation?.ticket != ticket) return;
    _navigation = null;
    if (accepted &&
        _foreground &&
        _tab == 1 &&
        identical(_run, page.run) &&
        scope == page.run.scope &&
        !libraryLoading &&
        !libraryInvalidated &&
        !busy &&
        can('canBrowse') &&
        (!assisted || assistedReady)) {
      await navigate();
    }
    if (!_disposed) notifyListeners();
  }

  void cancelLibrarySwitch() {
    _interruptedSection = null;
    _navigation = null;
    _openTimer?.cancel();
    _openTimer = null;
    _opening = null;
    _openGeneration++;
  }

  // Only an explicit source button can open another app. Wait for the selected
  // source and its actual capabilities, never a timer or a restored snapshot.
  Future<void> openLibrary(String target) async {
    if (!_foreground ||
        _tab != 1 ||
        !hasLibrary(target) ||
        !canNavigateLibrary) {
      return;
    }
    if (appending) {
      final title = target == appleMusic
          ? 'Apple Music'
          : hasMusicFolder
          ? 'Music'
          : 'Mango';
      return _afterPage(title, () => openLibrary(target));
    }
    if (state['source'] == target) {
      await _openingPage();
      return;
    }
    await _switchLibrary(target, shortcut: false);
  }

  Future<void> _switchLibrary(String target, {required bool shortcut}) async {
    _forgetAppleStart();
    final ticket = ++_openGeneration;
    _opening = (target: target, player: _coverScope, shortcut: shortcut);
    _openTimer = Timer(const Duration(seconds: 9), () {
      if (_disposed || ticket != _openGeneration) return;
      cancelLibrarySwitch();
      error = 'The player did not confirm the library switch.';
      notifyListeners();
    });
    notifyListeners();
    if (_disposed || ticket != _openGeneration) return;
    final sent = await invoke('send', {
      'type': 'SELECT_SOURCE',
      'args': {'source': target},
    });
    if (_disposed || ticket != _openGeneration) return;
    if (!sent) {
      cancelLibrarySwitch();
      notifyListeners();
    }
  }

  void _checkLibrarySwitch() {
    final opening = _opening;
    if (opening == null) return;
    if (!authorized ||
        _cancelling ||
        !_foreground ||
        _tab != 1 ||
        _coverScope != opening.player) {
      cancelLibrarySwitch();
      return;
    }
    if (opening.shortcut && !offersShortcut(opening.target)) {
      cancelLibrarySwitch();
      error = opening.target == mango
          ? 'Music folders are unavailable. Check folder access in Companion.'
          : 'Playlists are unavailable. Check Apple Music browsing in Companion.';
      return;
    }
    if (!hasLibrary(opening.target)) {
      cancelLibrarySwitch();
      error = 'This music app is no longer available on the player.';
      return;
    }
    if (state['source'] != opening.target || mutationPending) return;
    cancelLibrarySwitch();
    if (can('canBrowse') && !libraryLoading && !busy) {
      unawaited(
        opening.shortcut ? _openShortcut(opening.target) : _openingPage(),
      );
    }
  }

  Future<void> mangoCategories() async {
    if (!hasMangoCategories ||
        !_foreground ||
        _tab != 1 ||
        libraryInvalidated ||
        !canNavigateLibrary) {
      return;
    }
    if (appending) {
      return _afterPage('Mango categories', mangoCategories);
    }
    _parents.clear();
    await _browse({'parent': 'mango-native:root'});
  }

  String get scope =>
      '${state['source']}:${state['sourceEpoch']}:${caps['browseMode']}';
  // A sink change retires playback gestures, not the queue, scroll position
  // or the checked library rows. A legacy Companion has no outputRevision.
  Object _playbackGesture = Object();
  Object get playbackGesture => _playbackGesture;

  void _retirePlaybackGestures() {
    // Keep checked rows and the scroll position. A pending read may finish,
    // but a held tap or async lookup from the old screen cannot start music.
    _playbackGesture = Object();
    _run?.gesture = Object();
  }

  // Transport controls act on the track shown at pointer down. A different
  // album can have the same title. Keep that boundary independent of rows
  // and the output so that progress, cover loads and a route-only change
  // cannot cancel Pause. Never reuse an old gesture if a track comes back.
  Object _transportGesture = Object();
  Object get transportGesture => _transportGesture;
  Object get _transportTarget => (
    currentAppUnavailable,
    state['title'],
    state['artist'],
    state['album'],
    state['duration'],
    state['lyricsKey'],
    state['playing'] == true,
    caps['restartCurrent'] == true,
    hasAdjacentControls,
    _adjacentRevision(true),
    _adjacentRevision(false),
  );

  bool currentTransport(Object token) =>
      _foreground && !_disposed && identical(token, _transportGesture);

  static const _outputChanged = 'Audio output changed. Tap again to play.';
  Json get caps => object(state['capabilities']);
  _LibraryRun? _run;
  _PageRead? _reading;
  // After a timeout or a filter edit, a read may only restore the checked
  // viewport for a fresh tap.
  _PageRead? _finishingSongRead;
  int _tab = 0;
  bool _foreground = true;
  bool _libraryIntent = false;
  bool _queueIntent = false;
  Object? _finding;
  int? _target;
  Timer? _findTimeout;
  final _findAge = Stopwatch();
  String? listIssue;
  bool get locating => _finding != null;
  bool get appending => _reading != null;
  // The display can keep its place while Bluetooth returns. All commands,
  // searches and navigation still require the current, authorized _run.
  bool get waitingForFolder =>
      !authorized && _interruptedFolder != null && connectionPhase != 'failed';
  _LibraryRun? get _displayRun =>
      waitingForFolder ? _interruptedFolder!.run : _run;
  bool get showingRun => _displayRun != null;
  int? get locatingIndex => _target;
  String get selectionProgress {
    final read = _reading;
    if (read?.verifyPlaylist == true) return 'Checking playlist…';
    final index = _target;
    if (read != null &&
        read.songReturn != null &&
        read.forward &&
        index != null &&
        index >= read.run.end) {
      return 'Checking songs… ${read.run.end} of ${index + 1}';
    }
    return 'Finding your selection…';
  }

  Object? get listIdentity => _run?.gesture;
  Object? get listLocation => _run?.location;
  Object? get listScrollLocation => _displayRun?.scrollLocation;
  // Empty pages have no row revision. A held tap must survive ordinary
  // progress reports, but not a prompt, a permission change or a busy player.
  // Compare each native event, even when two arrive before the next paint.
  Object? get _emptyAppleTarget => appleLibrary && _run == null
      ? (
          recoverySection,
          can('canBrowse'),
          assistedReady,
          canWake,
          libraryInvalidated,
          libraryLoading,
          busy,
          routineStatus ? '' : status,
          error,
        )
      : null;
  Object _emptyLocation = Object();
  Object get sectionLocation => listLocation ?? _emptyLocation;
  // A cold launch can have only the last page. Its row count can never
  // reach the full listing total by continuing at that page.
  bool get partialMusicFolder =>
      _run != null && musicPage && !_run!.assisted && !fromBeginning;
  bool get listHasMore => !partialMusicFolder && _run?.hasMore == true;
  bool get waitingForMore => waitingForFolder && _displayRun!.hasMore;
  List<Json> get libraryRows => _displayRun?.rows ?? objects(library['items']);
  bool get automaticLibrary =>
      _lyricRequest == null &&
      _foreground &&
      _tab == 1 &&
      _libraryIntent &&
      _run != null &&
      !libraryInvalidated &&
      authorized;
  bool get automaticQueue =>
      _lyricRequest == null &&
      _foreground &&
      _tab == 2 &&
      _queueIntent &&
      can('continuousQueue') &&
      queueOffset == 0 &&
      queueRevision.isNotEmpty;
  bool get canExtendLibrary =>
      automaticLibrary &&
      folderQuery.trim().isEmpty &&
      !savingSection &&
      !busy &&
      !libraryLoading &&
      listHasMore &&
      can('canBrowse') &&
      (!assisted || assistedReady);
  bool get canExtendQueue => queueQuery.trim().isEmpty && _canAppendQueue;
  bool get _canAppendQueue =>
      automaticQueue &&
      !queueChanged &&
      !busy &&
      !queueLoading &&
      can('canReadQueue') &&
      queueNextOffset != null &&
      queueNextOffset == queue.length &&
      queueNextOffset! > 0;

  void _cancelFind() {
    _finishingSongRead = null;
    _findTimeout?.cancel();
    _findTimeout = null;
    _findAge.stop();
    _finding = null;
    _target = null;
    _playlistTarget = null;
  }

  void _clearList() {
    _coverSearch = null;
    _clearFolderSearch();
    _emptyLocation = Object();
    _cancelCoverBatch();
    _clearSelectionArt();
    _navigation = null;
    _cancelFind();
    _reading?.finish(false);
    _reading = null;
    _run = null;
    listIssue = null;
  }

  void _expireList() {
    _coverSearch = null;
    _clearFolderSearch();
    _cancelCoverBatch();
    _clearSelectionArt();
    _navigation = null;
    _run?.expired = true;
    _reading?.finish(false);
    _reading = null;
    _cancelFind();
    _libraryIntent = false;
    listIssue = null;
  }

  // Only keep a completed Music listing in memory for an automatic return.
  // A pending read, navigation, assisted page or playback never crosses over.
  ({String player, _LibraryRun run, List<(String?, int)> parents})?
  _interruptedFolder;

  void _rememberFolder() {
    _interruptedFolder = null;
    if (_tab != 1 ||
        busy ||
        libraryLoading ||
        !hasSavedPlayer ||
        !resumeOnOpen ||
        !directMusic ||
        !canSearchFolder ||
        _dispatchingConnection ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope) ||
        !_run!.matchesMusicPage(library, textValue(state['sourceEpoch']))) {
      return;
    }
    // Never carry a Mango category, page number or assisted parent as Back.
    for (final (folder, number) in _parents) {
      if (number != 0 ||
          (folder != null &&
              folder != 'music:root' &&
              !RegExp(r'^music:folder:.+$').hasMatch(folder))) {
        return;
      }
    }
    _interruptedFolder = (
      player: _coverScope,
      run: _run!,
      parents: _parents.toList(),
    );
  }

  void _checkFolderReturn(Json next) {
    final saved = _interruptedFolder;
    if (saved == null) return;
    _interruptedFolder = null;
    final run = saved.run;
    if (_tab != 1 ||
        busy ||
        !resumeOnOpen ||
        !hasSavedPlayer ||
        _dispatchingConnection ||
        controlRequestAvailable ||
        run.scope != scope ||
        _app(mango) == null ||
        caps['canBrowse'] != true ||
        caps['canBrowseMusicFolder'] != true ||
        !run.matchesMusicPage(next, textValue(state['sourceEpoch']))) {
      return;
    }
    if (!authorized) {
      // A background retry can expire while the phone sleeps. Native resume
      // can still reconnect to that saved player on open. Keep only the
      // checked folder in memory. A failure must still show Connect, never
      // a spurious active retry or Cancel button.
      final dormant = !_foreground && connectionPhase == 'failed';
      if (dormant ||
          const {
            'retrying',
            'connecting',
            'waiting',
          }.contains(connectionPhase)) {
        _interruptedFolder = saved;
      }
      return;
    }
    if (saved.player != _coverScope || !directMusic) return;
    run.location = Object();
    run.gesture = Object();
    _run = run;
    _parents.addAll(saved.parents);
    _libraryIntent = false;
  }

  // Current native bridges attach the source and epoch to every completed
  // folder. Never splice, reload or play a page against a different grant.
  bool _wrongFolderBinding(Json next) {
    if (next['musicFolder'] != true ||
        !(next.containsKey('scopeSource') ||
            next.containsKey('scopeEpoch') ||
            _run?.frame.containsKey('scopeEpoch') == true)) {
      return false;
    }
    final epoch = textValue(state['sourceEpoch']);
    return !directMusic ||
        epoch.isEmpty ||
        next['uiAssisted'] == true ||
        next['scopeSource'] != mango ||
        next['scopeEpoch'] != epoch ||
        next['revision'] != epoch;
  }

  void _acceptLibrary(Json next) {
    final run = _run;
    final read = _reading;
    if (!authorized || _cancelling || (run != null && run.scope != scope)) {
      _clearList();
      library = next['loading'] == true ? {} : next;
      return;
    }
    if (_wrongFolderBinding(next)) {
      if (run != null) {
        _expireList();
      } else {
        library = {...next, 'invalidated': true};
      }
      return;
    }
    if (run != null) {
      if (!can('canBrowse') ||
          (run.assisted && !assistedReady) ||
          (run.frame['musicFolder'] == true && !hasMusicFolder)) {
        _expireList();
        return;
      }
      if (read != null && next['loading'] == true) return;
      if (next.containsKey('playlistCheckRevision')) {
        final firstHint = !run.checkOnly;
        if (!appleLibrary ||
            !canWake ||
            !can('canPlayItem') ||
            next['scopeEpoch'] != state['sourceEpoch'] ||
            !RegExp(r'^[0-9a-f]{32}$').hasMatch(_coverScope) ||
            (read != null && firstHint) ||
            !run.acceptCheck(next)) {
          _expireList();
          return;
        }
        if (firstHint) {
          _clearSelectionArt();
          _libraryIntent = false;
          _cancelFind();
        }
        library = next;
        return;
      }
      if (run.sameFrame(next)) {
        if (next['invalidated'] == true || run.checkOnly) _expireList();
        library = next;
        return;
      }
      if (read != null) {
        _clearSelectionArt();
        if (!identical(read.run, run)) {
          _expireList();
          return;
        }
        if (read.songReturn case final lookup?) {
          final readOnly = identical(_finishingSongRead, read);
          if (!_foreground ||
              _tab != 1 ||
              (!readOnly &&
                  (!locating ||
                      !identical(_finding, read.requestGesture) ||
                      _target != lookup.index)) ||
              mutationPending ||
              !appleLibrary ||
              !canWake ||
              !can('canPlayItem') ||
              next['scopeEpoch'] != state['sourceEpoch'] ||
              !run.returnToSongs(next, lookup, read.forward)) {
            _expireList();
            return;
          }
          if (readOnly) {
            _finishingSongRead = null;
            _libraryIntent = false;
            run.gesture = Object();
            // Typing dismisses the timeout notice, even during this read.
            if (listIssue != null) {
              listIssue = 'Song unchanged. Tap a song to continue.';
            }
          }
        } else if (read.verifyPlaylist || read.playlistReturnIndex != null) {
          final active = read.checkBeforeScroll
              ? run.checkOnly && _libraryIntent && read.verifyPlaylist
              : locating && identical(_finding, read.requestGesture);
          if (!active ||
              !_foreground ||
              _tab != 1 ||
              mutationPending ||
              !appleLibrary ||
              !canWake ||
              !can('canPlayItem') ||
              next['scopeEpoch'] != state['sourceEpoch'] ||
              !run.refreshPlaylist(
                next,
                returnIndex: read.playlistReturnIndex,
              )) {
            _expireList();
            return;
          }
        } else if (read.reopen) {
          if (!locating ||
              mutationPending ||
              !appleLibrary ||
              next['scopeSource'] != appleMusic ||
              next['scopeEpoch'] != state['sourceEpoch'] ||
              !run.matchesReopen(next)) {
            _expireList();
            return;
          }
          _libraryIntent = false;
          final replacement = _LibraryRun(scope, next);
          read.replacementGesture = replacement.gesture;
          _run = replacement;
        } else if (!run.move(next, read.forward)) {
          _expireList();
          return;
        }
        library = next;
        _reading = null;
        read.finish(true);
        return;
      }
      if (run.checkOnly) {
        _expireList();
        return;
      }
      if (run.renew(next)) {
        _renewSelectionArt(run);
        library = next;
        return;
      }
      if (run.expired && next.isEmpty) return;
      _clearList();
    }
    library = next;
    if (next.containsKey('playlistCheckRevision')) {
      // A check is meaningful only within the original live list.
      library = {...next, 'invalidated': true};
      return;
    }
    if (_LibraryRun.eligible(next)) _run = _LibraryRun(scope, next);
  }

  Future<bool> _moveList(
    _LibraryRun run, {
    required bool forward,
    _SongReturn? songReturn,
    bool Function()? stillRequested,
  }) async {
    if (_disposed ||
        !_foreground ||
        _tab != 1 ||
        !identical(run, _run) ||
        _reading != null ||
        run.expired ||
        !can('canBrowse') ||
        mutationPending ||
        _dispatchingMutation ||
        (run.assisted && !assistedReady) ||
        (forward ? nextPage == null : !run.canReturn)) {
      return false;
    }
    if (run.checkOnly) return false;
    final parent = run.assisted
        ? library[forward ? 'parent' : 'previousId']
        : run.continuation.isEmpty
        ? null
        : run.continuation;
    final number = forward ? nextPage! : (page - 1).clamp(0, page);
    final walk = songReturn != null && forward
        ? run.walkParent(songReturn.index)
        : null;
    return _readPage(_PageRead(run, forward, songReturn: songReturn), {
      'parent': walk ?? parent,
      'page': number,
    }, stillRequested: stillRequested);
  }

  Future<bool> _readPage(
    _PageRead read,
    Json args, {
    bool Function()? stillRequested,
  }) async {
    final gesture = _finding;
    read.requestGesture = gesture;
    _reading = read;
    read.deadline = Timer(const Duration(seconds: 13), () {
      if (!identical(_reading, read)) return;
      _expireList();
      notifyListeners();
    });
    notifyListeners();
    if (!identical(_reading, read)) return false;
    if ((gesture != null && !identical(gesture, _finding)) ||
        stillRequested?.call() == false) {
      if (identical(_finishingSongRead, read)) _finishingSongRead = null;
      _reading = null;
      read.finish(false);
      if (!_disposed) notifyListeners();
      return false;
    }
    // Only request live controls when revisiting an already displayed row.
    final ok = gesture != null
        ? await invoke('browse', args)
        : await _requestBrowse(args);
    if (!ok && identical(_reading, read)) {
      _expireList();
      notifyListeners();
    }
    return read.result.future;
  }

  Future<void> extendLibrary() async {
    if (!canExtendLibrary) return;
    final run = _run!;
    if (run.checkOnly) {
      if (!run.canCheckPlaylist ||
          !canWake ||
          !appleLibrary ||
          !await _readPage(
            _PageRead(
              run,
              false,
              verifyPlaylist: true,
              checkBeforeScroll: true,
            ),
            {'parent': _LibraryRun.checkPlaylist, 'page': run.page},
          )) {
        return;
      }
    }
    final count = run.rows.length;
    final visited = <(int, int)>{};
    // Tapping an earlier row can rewind the source arbitrarily far. Walk
    // back to the frontier without requiring a new scroll notification for
    // each viewport whose rows are already rendered.
    while (identical(run, _run) &&
        canExtendLibrary &&
        run.rows.length == count) {
      if (!visited.add((run._start, run.end)) ||
          !await _moveList(run, forward: true)) {
        return;
      }
    }
  }

  // Scrolling can change the live source controls during a tap. Walk by
  // read-only BROWSE requests to the tapped row, then dispatch exactly once
  // using the newly verified current frame. Losing the tab, foreground,
  // authorization, source, capability or gesture deadline cancels the tap.
  Future<void> activateRow(
    Object identity,
    int index,
    Json item, {
    PlaylistAction? playlist,
  }) async {
    final run = _run;
    if (run == null ||
        !identical(run.gesture, identity) ||
        busy ||
        run.expired ||
        _disposed ||
        !_foreground ||
        _tab != 1 ||
        index < 0 ||
        index >= run.rows.length ||
        !identical(run.rows[index], item) ||
        playlist != null &&
            (index != 0 ||
                !hasPlaylistActions ||
                !can('canPlayItem') ||
                !assistedReady ||
                run.frame['scopeEpoch'] != state['sourceEpoch'])) {
      return;
    }
    final folder = item['browsable'] == true;
    final player = _coverScope;
    final output = _playbackGesture;
    _cancelCoverBatch();
    final ticket = Object();
    _finding = ticket;
    _playlistTarget = playlist;
    _target = playlist == null ? index : null;
    _findAge
      ..reset()
      ..start();
    const budget = Duration(seconds: 25);
    bool current([_LibraryRun? replacement]) =>
        !_disposed &&
        identical(ticket, _finding) &&
        identical(output, _playbackGesture) &&
        identical(identity, run.gesture) &&
        _foreground &&
        _tab == 1 &&
        _findAge.elapsed < budget &&
        identical(_run, replacement ?? run) &&
        player == _coverScope &&
        scope == run.scope &&
        (playlist == null ||
            (hasPlaylistActions &&
                run.frame['scopeSource'] == appleMusic &&
                run.frame['scopeEpoch'] == state['sourceEpoch'])) &&
        !libraryInvalidated &&
        !mutationPending &&
        !_dispatchingMutation &&
        can('canBrowse') &&
        (!run.assisted || assistedReady) &&
        (folder ||
            (can('canPlayItem') &&
                currentMusicReady &&
                item['playable'] == true));
    void stop() {
      if (!identical(ticket, _finding)) return;
      _cancelFind();
      listIssue = !identical(output, _playbackGesture)
          ? _outputChanged
          : playlist != null
          ? 'Couldn’t verify this playlist. Reopen it and try again.'
          : 'Couldn’t verify this row. Tap it again or reopen the library.';
      if (!_disposed) notifyListeners();
    }

    _findTimeout = Timer(budget, () {
      final read = _reading;
      if (identical(ticket, _finding) &&
          read != null &&
          read.songReturn != null &&
          identical(ticket, read.requestGesture) &&
          read.forward &&
          run.frame['appleSongWalk'] == true) {
        _cancelFind();
        _finishingSongRead = read;
        _libraryIntent = false;
        listIssue = 'Song unchanged. Finishing the check…';
        if (!_disposed) notifyListeners();
      } else {
        stop();
      }
    });
    listIssue = null;
    if (playlist != null || appending || run.live(index) == null) {
      notifyListeners();
    }
    try {
      if (_reading case final pending?) {
        if (!await pending.result.future) return;
      }
      if (current() &&
          folder &&
          appleLibrary &&
          run.canReopen(index) &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player) &&
          run.frame['scopeSource'] == appleMusic &&
          run.frame['scopeEpoch'] == state['sourceEpoch']) {
        final read = _PageRead(run, false, reopen: true);
        if (!await _readPage(read, {'section': appleSection})) return;
        final replacement = _run;
        if (replacement == null ||
            !identical(read.replacementGesture, replacement.gesture) ||
            !current(replacement) ||
            !appleLibrary) {
          return;
        }
        final row = replacement.live(index);
        if (row == null || !_LibraryRun._matches(item, row)) return;
        _cancelFind();
        await open(
          {...row, if (row['thumbKey'] == null) 'thumbKey': item['thumbKey']},
          revision: textValue(replacement.frame['revision']),
          sourceScope: replacement.scope,
        );
        return;
      }
      if (current() &&
          !folder &&
          appleLibrary &&
          canWake &&
          run.canReturnToPlaylist(index) &&
          run.frame['scopeEpoch'] == state['sourceEpoch'] &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player)) {
        final read = _PageRead(run, false, playlistReturnIndex: index);
        if (!await _readPage(read, {
              'parent': _LibraryRun.firstPlaylist,
              'page': 0,
            }) ||
            !current() ||
            !canWake ||
            !run.livePlaylist ||
            run.live(index) == null) {
          return;
        }
      }
      _SongReturn? songReturn;
      if (current() &&
          !folder &&
          appleLibrary &&
          canWake &&
          run.canReturnToSongs(index) &&
          run.frame['scopeEpoch'] == state['sourceEpoch'] &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player)) {
        songReturn = _SongReturn(run, index);
        final read = _PageRead(run, false, songReturn: songReturn);
        if (!await _readPage(read, {
              'parent': _LibraryRun.firstSongs,
              'page': 0,
            }) ||
            !current() ||
            !canWake) {
          return;
        }
      }
      // After a timeout, only a new tap can start another lookup.
      if (songReturn == null &&
          current() &&
          !folder &&
          appleLibrary &&
          canWake &&
          run.canContinueSongs(index) &&
          run.frame['scopeEpoch'] == state['sourceEpoch'] &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player)) {
        songReturn = _SongReturn(run, index);
      }
      // A just-started Apple Music can recreate its window on the first
      // wake. For a row that is already on the live second page, reacquire
      // the first page before walking back to this row. Both pages must
      // match in full, in the original collection, under the same gesture.
      // Older companions omit the two hints and keep the normal path.
      if (current() &&
          appleLibrary &&
          canWake &&
          can('appleCheckPage') &&
          !run.checkOnly &&
          run.canRetrace &&
          (playlist == null || !run.livePlaylist) &&
          run.live(index) != null &&
          run.frame['scopeEpoch'] == state['sourceEpoch'] &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player)) {
        final before = run.frame;
        if (!await _moveList(run, forward: false) || !current()) return;
        if (!run.retraced(run._first)) {
          _expireList();
          notifyListeners();
          return;
        }
        if (run.live(index) == null) {
          if (!await _moveList(run, forward: true) || !current()) return;
          if (!run.retraced(before) || run.live(index) == null) {
            _expireList();
            notifyListeners();
            return;
          }
        }
      }
      final visited = <(int, int)>{};
      while (current() &&
          (playlist == null ? run.live(index) == null : !run.livePlaylist)) {
        final forward = playlist == null && run.directionTo(index) > 0;
        if (!visited.add((run._start, run.end)) ||
            songReturn != null && (!canWake || !appleLibrary || !forward) ||
            !await _moveList(run, forward: forward, songReturn: songReturn)) {
          return;
        }
      }
      if (songReturn != null && (!canWake || !appleLibrary)) return;
      if (current() &&
          !folder &&
          appleLibrary &&
          canWake &&
          run.canCheckPlaylist &&
          run.frame['scopeEpoch'] == state['sourceEpoch'] &&
          RegExp(r'^[0-9a-f]{32}$').hasMatch(player)) {
        // On wake even a newly loaded playlist can have changed. Bind
        // this tap to the fresh rows before sending any playback.
        final read = _PageRead(run, false, verifyPlaylist: true);
        if (!await _readPage(read, {
          'parent': _LibraryRun.checkPlaylist,
          'page': run.page,
        })) {
          return;
        }
      }
      if (!current() || run.checkOnly) return;
      final fresh = run.live(index);
      if (fresh == null ||
          !_LibraryRun._matches(item, fresh) ||
          textValue(fresh['id']).isEmpty) {
        return;
      }
      final revision = textValue(library['revision']);
      if (playlist != null) {
        // The first row anchors the return to this list. Never play that
        // row as a substitute when the requested header action is gone.
        final id = textValue(run.frame[playlist.key]);
        if (!run.livePlaylist ||
            !run.sameFrame(library) ||
            libraryLoading ||
            revision.isEmpty ||
            library[playlist.key] != id ||
            library['scopeSource'] != appleMusic ||
            library['scopeEpoch'] != state['sourceEpoch']) {
          return;
        }
        _cancelFind();
        await command('PLAY_ITEM', {
          'item': id,
          'revision': revision,
        }, 'canPlayItem');
        return;
      }
      _cancelFind();
      if (folder) {
        // Copy display metadata only after the fresh source control matched.
        await open(
          {
            ...fresh,
            if (fresh['thumbKey'] == null) 'thumbKey': item['thumbKey'],
            if (fresh['position'] == null) 'position': item['position'],
          },
          revision: revision,
          sourceScope: scope,
        );
      } else {
        await playItem(fresh, revision: revision, sourceScope: scope);
      }
    } finally {
      stop();
    }
  }

  bool rowPending(int index) {
    if (_target == index) return true;
    final row = _run?.live(index);
    return row != null && waitingForRow(queue: false, id: textValue(row['id']));
  }

  // Keep the text and visible results on the phone. A search is tied to one
  // complete or extendable queue starting at zero, never a detached page.
  Object _queueLocation = Object();
  Object _queueFilter = Object();
  Object get queueFilter => _queueFilter;
  String? _queueQuery;
  Timer? _queueDelay;
  Object? _queueScan;
  bool get readingQueueNames => _queueScan != null;
  String get queueQuery => _queueQuery ?? '';
  bool get searchingQueue => _queueQuery != null;
  Object? get queueLocation =>
      can('canReadQueue') &&
          can('continuousQueue') &&
          queueRevision.isNotEmpty &&
          !queueChanged &&
          queue.isNotEmpty &&
          queueOffset == 0 &&
          _validQueuePage
      ? _queueLocation
      : null;

  bool _currentQueue(Object location) =>
      !_disposed &&
      _foreground &&
      _tab == 2 &&
      identical(location, queueLocation);

  void _clearQueueSearch() {
    _queueLocation = Object();
    if (_queueQuery == null) return;
    _changeQueueFilter(null);
  }

  void _changeQueueFilter(String? value) {
    _queueDelay?.cancel();
    _queueDelay = null;
    _queueScan = null;
    _queueQuery = value;
    _queueFilter = Object();
    _queueGesture = Object();
  }

  void startQueueSearch(Object location) {
    if (!_currentQueue(location) || searchingQueue || busy || queueLoading) {
      return;
    }
    _changeQueueFilter('');
    notifyListeners();
  }

  void closeQueueSearch(Object location) {
    if (!_currentQueue(location) || !searchingQueue) return;
    _clearQueueSearch();
    notifyListeners();
  }

  void editQueueSearch(Object location, String text) {
    if (!_currentQueue(location) || !searchingQueue || text == _queueQuery) {
      return;
    }
    _changeQueueFilter(text);
    final filter = _queueFilter;
    if (text.trim().isNotEmpty && queueNextOffset != null && !busy) {
      _queueDelay = Timer(const Duration(milliseconds: 400), () {
        unawaited(readQueueNames(location, filter));
      });
    }
    notifyListeners();
  }

  Future<void> readQueueNames(Object location, Object filter) async {
    bool current() =>
        _currentQueue(location) &&
        identical(filter, _queueFilter) &&
        queueQuery.trim().isNotEmpty &&
        queueNextOffset != null &&
        !busy;
    if (!current() || readingQueueNames) return;
    _queueDelay?.cancel();
    final ticket = _queueScan = Object();
    // A changed filter may reuse a page in flight. Only a checked append
    // advances the scan. A timeout, truncation or cancellation ends it.
    try {
      for (
        var i = 0;
        i < _searchPageLimit && current() && identical(ticket, _queueScan);
        i++
      ) {
        final pending = _queuePageResult;
        if (pending != null) {
          if (!await pending.future) return;
        } else {
          if (queueLoading) return;
          _queueIntent = true;
          if (!await _appendQueue(search: ticket)) return;
        }
      }
    } finally {
      if (identical(ticket, _queueScan)) {
        _queueScan = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  int? _queueRead;
  Completer<bool>? _queuePageResult;
  Timer? _queueTimeout;
  Timer? _queueUpdate;
  String? _requestedAppleRevision;
  Object _queueGesture = Object();
  Object get queueGesture => _queueGesture;
  static final _queueRevisionPattern = RegExp(r'^[a-f0-9]{64}$');
  static final _queueOutputPattern = RegExp(r'^[a-f0-9]{32}$');
  // Apple Music's public queue is relative to the current song. After a
  // skip the same ID can refer to a different song, even within one epoch.
  String? get _appleRevision =>
      state['source'] == appleMusic && state.containsKey('appleQueueRevision')
      ? textValue(state['appleQueueRevision'])
      : null;

  bool get queueChanged {
    final live = _appleRevision;
    return live != null &&
        queueRevision.isNotEmpty &&
        (!_queueRevisionPattern.hasMatch(live) || live != queueRevision);
  }

  bool get updatingQueue => _queueUpdate != null || queueLoading;

  void _cancelQueueUpdate() {
    _queueUpdate?.cancel();
    _queueUpdate = null;
  }

  bool get _mayUpdateQueue =>
      _lyricRequest == null &&
      !_disposed &&
      _foreground &&
      _tab == 2 &&
      _queueIntent &&
      can('continuousQueue') &&
      queueChanged &&
      can('canReadQueue') &&
      !queueLoading &&
      !busy &&
      !libraryLoading &&
      queuePage.isNotEmpty &&
      _queueRevisionPattern.hasMatch(_appleRevision ?? '') &&
      _requestedAppleRevision != _appleRevision;

  // Collapse a burst of source changes. The timer remembers no playback
  // command, only the intent to read a visible, already loaded queue.
  void _checkQueueChange() {
    if (!_mayUpdateQueue) {
      _cancelQueueUpdate();
      if (!queueChanged) _requestedAppleRevision = null;
      return;
    }
    _queueUpdate ??= Timer(const Duration(milliseconds: 350), () {
      _queueUpdate = null;
      if (_mayUpdateQueue) unawaited(_readQueue(0, updating: true));
    });
  }

  bool get _validQueuePage {
    final total = queueTotal;
    final end = queueOffset + queue.length;
    final next = queuePage['nextOffset'];
    return queuePage['offset'] is int &&
        queueOffset >= 0 &&
        total != null &&
        total <= 10000 &&
        end <= total &&
        (next == null
            ? end == total
            : next is int && next == end && next < total && queue.isNotEmpty);
  }

  bool isCurrentAppleRow(int index) {
    final id = state['appleQueueItem'];
    return authorized &&
        !queueChanged &&
        !queueLoading &&
        can('canReadQueue') &&
        _validQueuePage &&
        _appleRevision == queueRevision &&
        _queueRevisionPattern.hasMatch(queueRevision) &&
        id is String &&
        RegExp(r'^(0|[1-9][0-9]{0,18})$').hasMatch(id) &&
        _queueIndex[id] == index &&
        index >= 0 &&
        index < queue.length &&
        textValue(state['title']).trim().isNotEmpty &&
        textValue(state['title']).trim() ==
            textValue(queue[index]['title']).trim() &&
        ((state['playbackState'] == 3 && state['playing'] == true) ||
            (state['playbackState'] == 2 && state['playing'] == false));
  }

  final _queueIndex = <String, int>{};
  bool _numberedQueue = false;
  void _indexQueue() {
    _queueIndex.clear();
    _numberedQueue = true;
    for (var index = 0; index < queue.length; index++) {
      final id = textValue(queue[index]['id']);
      if (id != '${queueOffset + index + 1}') _numberedQueue = false;
      if (id.isNotEmpty) {
        _queueIndex[id] = _queueIndex.containsKey(id) ? -1 : index;
      }
    }
  }

  bool get _mangoQueue =>
      _numberedQueue &&
      state['source'] == mango &&
      can('canReadQueue') &&
      can('canPlayNativeItem') &&
      can('canPlayMangoQueue') &&
      !can('canPlayQueueItem') &&
      _queueRevisionPattern.hasMatch(queueRevision) &&
      _queueOutputPattern.hasMatch(textValue(state['outputRevision'])) &&
      queuePage['offset'] is int &&
      queueOffset >= 0 &&
      queueTotal != null &&
      queueTotal! <= 10000 &&
      queueOffset + queue.length <= queueTotal!;

  bool canSelectQueueRow(int index) {
    if (queueChanged || index < 0 || index >= queue.length) return false;
    if (state['source'] == appleMusic &&
        (!can('canReadQueue') ||
            (_appleRevision != null &&
                (!_validQueuePage ||
                    !_queueRevisionPattern.hasMatch(queueRevision))))) {
      return false;
    }
    final row = queue[index];
    if (_queueIndex[row['id']] != index) return false;
    if (!row.containsKey('mangoPlayable')) return can('canPlayQueueItem');
    return _mangoQueue &&
        row['mangoPlayable'] == true &&
        row['id'] == '${queueOffset + index + 1}' &&
        textValue(row['title']).trim().isNotEmpty;
  }

  // The marker is display-only. A live session can change tracks without
  // changing the ordered queue or the identity of a held selection.
  bool isCurrentMangoRow(int index) {
    if (queueLoading ||
        !_mangoQueue ||
        !canSelectQueueRow(index) ||
        state['mangoQueuePosition'] is! int ||
        state['mangoQueuePosition'] != queueOffset + index + 1) {
      return false;
    }
    final key = state['mangoTrackKey'];
    final row = queue[index];
    return key is String &&
        _queueOutputPattern.hasMatch(key) &&
        row['mangoTrackKey'] == key &&
        textValue(state['title']).trim() == textValue(row['title']).trim() &&
        ((state['playbackState'] == 3 && state['playing'] == true) ||
            (state['playbackState'] == 2 && state['playing'] == false));
  }

  bool get hasQueueActions => queue.isEmpty
      ? can('canPlayQueueItem') || _mangoQueue
      : queue.asMap().keys.any(canSelectQueueRow);

  // A held tap may outlive a queue reload, even if the next notification
  // restores the original items before Flutter has drawn a frame.
  Object get _queueTarget => (
    queueRevision,
    _appleRevision,
    queueOffset,
    queueTotal,
    _nativeQueueLoading,
    can('canReadQueue'),
    can('canPlayQueueItem'),
    _mangoQueue,
  );
  void _finishQueueRead({bool appended = false}) {
    _queuePageResult?.complete(appended);
    _queuePageResult = null;
    _queueRead = null;
    _queueTimeout?.cancel();
    _queueTimeout = null;
  }

  void _acceptQueue(Json data, bool reset) {
    final next = objects(data['queue']);
    final revision = textValue(data['queueRevision']);
    final meta = object(data['queuePage']);
    final offset = meta['offset'];
    _nativeQueueLoading = data['queueLoading'] == true;
    if (!reset &&
        authorized &&
        can('continuousQueue') &&
        queueOffset == 0 &&
        revision.isNotEmpty &&
        revision == queueRevision &&
        meta['total'] == queueTotal &&
        offset is int &&
        offset > 0 &&
        next.isNotEmpty) {
      if (offset == _queueRead &&
          offset == queue.length &&
          !_nativeQueueLoading &&
          queueTotal != null &&
          offset + next.length <= queueTotal! &&
          (meta['nextOffset'] == null
              ? offset + next.length == queueTotal!
              : offset + next.length == meta['nextOffset'])) {
        queue = [...queue, ...next];
        queuePage = {...meta, 'offset': 0};
        _finishQueueRead(appended: true);
        return;
      }
      if (offset + next.length == queue.length &&
          next.asMap().entries.every(
            (e) =>
                e.value['id'] == queue[offset + e.key]['id'] &&
                e.value['title'] == queue[offset + e.key]['title'] &&
                e.value['mangoPlayable'] ==
                    queue[offset + e.key]['mangoPlayable'] &&
                e.value['mangoTrackKey'] ==
                    queue[offset + e.key]['mangoTrackKey'],
          )) {
        return;
      }
    }
    if (reset ||
        revision != queueRevision ||
        !_nativeQueueLoading && offset != 0) {
      _finishQueueRead();
    }
    queue = next;
    queueRevision = revision;
    queuePage = meta;
  }

  Future<void> extendQueue() async {
    if (!canExtendQueue) return;
    await _appendQueue();
  }

  Future<bool> _appendQueue({Object? search}) async {
    if (!_canAppendQueue) return false;
    final offset = queueNextOffset!;
    final receipt = _queuePageResult = Completer<bool>();
    _queueRead = offset;
    _queueTimeout = Timer(const Duration(seconds: 13), () {
      if (_disposed || !identical(receipt, _queuePageResult)) return;
      _finishQueueRead();
      _queueIntent = false;
      notifyListeners();
    });
    if (!await _readQueue(offset, extending: true, search: search) &&
        identical(receipt, _queuePageResult)) {
      _finishQueueRead();
      _queueIntent = false;
      if (!_disposed) notifyListeners();
    }
    // Ordinary scrolling only waits for dispatch. A name search needs
    // the actual page before it can request another offset.
    return search == null || await receipt.future;
  }

  bool get busy => _finishingSongRead != null || _busyExceptSongRead;
  bool get _busyExceptSongRead =>
      _coverBatchRead != null ||
      _navigation != null ||
      locating ||
      _opening != null ||
      mutationPending ||
      _dispatchingMutation ||
      _cancelling;
  bool can(String capability) =>
      authorized &&
      !_cancelling &&
      caps[capability] == true &&
      !currentAppUnavailable;
  bool action(String capability) => can(capability) && !busy;

  // Presence changes the meaning of the controls. An empty or damaged
  // offer must never turn a deliberate Play into an ordinary paused skip.
  bool get hasAdjacentControls =>
      state['source'] == mango && state.containsKey('mangoAdjacent');

  String? _adjacentRevision(bool forward) {
    final idle =
        state['playbackState'] == 2 ||
        (caps['restartCurrent'] == true &&
            const {0, 1, 6}.contains(state['playbackState']));
    if (!hasAdjacentControls ||
        state['playing'] != false ||
        !idle ||
        caps['canPlayNativeItem'] != true ||
        caps['canReadQueue'] != true ||
        caps[forward ? 'canNext' : 'canPrevious'] != true ||
        !RegExp(
          r'^[a-f0-9]{32}$',
        ).hasMatch(textValue(state['outputRevision']))) {
      return null;
    }
    final choice = state['mangoAdjacent'];
    if (choice is! Map ||
        choice['next'] is! bool ||
        choice['previous'] is! bool ||
        choice[forward ? 'next' : 'previous'] != true) {
      return null;
    }
    final value = choice['revision'];
    return value is String && RegExp(r'^[a-f0-9]{32}$').hasMatch(value)
        ? value
        : null;
  }

  bool canStep(bool forward) =>
      action(forward ? 'canNext' : 'canPrevious') &&
      (!hasAdjacentControls || _adjacentRevision(forward) != null);

  Future<bool> step(bool forward) async {
    if (!canStep(forward)) return false;
    final capability = forward ? 'canNext' : 'canPrevious';
    if (!hasAdjacentControls) {
      return command(forward ? 'NEXT' : 'PREVIOUS', {}, capability);
    }
    return command('PLAY_ADJACENT', {
      'direction': forward ? 'next' : 'previous',
      'revision': _adjacentRevision(forward),
    }, capability);
  }

  bool get _canSeek =>
      action('canSeek') &&
      progress.hasCurrentPosition &&
      ((state['playbackState'] == 2 && state['playing'] == false) ||
          (state['playbackState'] == 3 &&
              state['playing'] == true &&
              progress.estimated));

  bool get canSeekBackward => _canSeek;

  bool get canSeekLyrics =>
      _canSeek &&
      _lyricRequest != null &&
      lyrics != null &&
      !libraryLoading &&
      !readingPlayerLyrics;

  Future<void> seekLyricLine(
    int position, {
    required Object session,
    required Object track,
    required Object output,
  }) async {
    if (!identical(session, _lyricRequest) ||
        !currentTransport(track) ||
        !identical(output, _playbackGesture) ||
        !canSeekLyrics ||
        position < 0 ||
        position >= progress.durationMs!) {
      return;
    }
    await _seekTo(position);
  }

  Future<void> seekBackward() async {
    // Recheck at activation: an old gesture callback may outlive a foreground sample.
    if (!canSeekBackward) return;
    await _seekTo(
      (progress.positionMs! - 10000).clamp(0, progress.durationMs!),
    );
  }

  Future<void> _seekTo(int position) async {
    // Do not derive another seek from the sample already used by this request.
    progress.invalidate();
    await command('SEEK', {'position': position}, 'canSeek');
  }

  Json get volume => object(state['volume']);
  // Sliders use the reported route category. Optional range controls
  // separately support custom names. Keep those out of confirmations.
  String get outputCategory => switch (volume['outputLabel']) {
    'Wired headphones' => 'Wired headphones',
    'Bluetooth audio' => 'Bluetooth audio',
    'USB audio' => 'USB audio',
    'Speaker' => 'Speaker',
    _ => 'Player output',
  };
  // Bind a press or drag to the original level, range and output.
  // A fresh snapshot cannot grant an old gesture permission on a new output.
  Object _volumeGesture = Object();
  Object get volumeGesture => _volumeGesture;
  // Browsing normally cannot issue a volume write. A visible, deliberately
  // opened sheet grants access only to the current device-scale output.
  // The reference remains valid for a wheel move, not a different route.
  Object? _browsingVolume;
  Object? beginBrowsingVolume(Object gesture) {
    if (_disposed ||
        !_foreground ||
        (_tab != 1 && _tab != 2) ||
        _browsingVolume != null ||
        _lyricRequest != null ||
        deviceVolume == null ||
        !identical(gesture, _volumeGesture)) {
      return null;
    }
    final panel = Object();
    _browsingVolume = panel;
    _volumeGesture = Object();
    notifyListeners();
    return panel;
  }

  bool browsingVolumeVisible(Object panel) =>
      !_disposed && identical(panel, _browsingVolume);

  void endBrowsingVolume(Object panel) {
    if (!browsingVolumeVisible(panel)) return;
    _browsingVolume = null;
    _volumeGesture = Object();
    notifyListeners();
  }

  bool get _volumeVisible =>
      _tab == 0 ||
      ((_browsingVolume != null || _lyricRequest != null) &&
          (_tab == 1 || _tab == 2));

  Object? get _browsingOutput {
    final scale = deviceVolume;
    if (scale == null) return null;
    return (
      state['outputRevision'],
      volume['outputLabel'],
      scale.minimum,
      scale.maximum,
      scale.token,
    );
  }

  // Only a player state advances this id. A successful method call, a
  // library event or the end of a busy indication can repeat an old level.
  String _volumeSample = '';
  String? _waitingForLevelAfter;
  bool _volumeReadPending = false;
  bool _stateReadPending = false;
  bool _refreshingVolume = false;
  // The method response can arrive before the first native status event.
  Timer? _volumeReceipt;

  void _finishVolumeReceipt() {
    _volumeReceipt?.cancel();
    _volumeReceipt = null;
  }

  // A bridge error or a repeated foreground snapshot can leave the local
  // sample stale even if native code has already stopped waiting.
  bool get _needsVolumeRead =>
      !_disposed &&
      _foreground &&
      _volumeVisible &&
      authorized &&
      !busy &&
      _volumeReceipt == null &&
      !_stateReadPending &&
      checkingVolume;
  bool get canRefreshVolume => !_refreshingVolume && _needsVolumeRead;

  Future<void> refreshVolume() async {
    if (!canRefreshVolume) return;
    _refreshingVolume = true;
    notifyListeners();
    try {
      if (_needsVolumeRead) await command('GET_STATE');
    } finally {
      _refreshingVolume = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool get checkingVolume =>
      _volumeReadPending ||
      _volumeSample.isEmpty ||
      _waitingForLevelAfter != null;
  bool get _volumeReady =>
      !_disposed && _foreground && _volumeVisible && !checkingVolume;

  void _acceptVolumeSample(String sample) {
    _finishVolumeReceipt();
    if ((!authorized || sample.trim().isEmpty) && _volumeSample.isNotEmpty) {
      _waitingForLevelAfter = _volumeSample;
    }
    _volumeSample = authorized && sample.trim().isNotEmpty ? sample : '';
    if (_volumeSample.isEmpty ||
        !_foreground ||
        mutationPending ||
        _volumeReadPending) {
      return;
    }
    if (_volumeSample != _waitingForLevelAfter) _waitingForLevelAfter = null;
  }

  Object get _volumeTarget => (
    can('canAdjustVolume'),
    volume['verified'],
    volume['profileId'],
    volume['current'],
    volume['verifiedMinimum'],
    volume['verifiedMaximum'],
    volume['levelToken'],
    volume['outputLabel'],
    volume['minimum'],
    volume['maximum'],
  );

  DeviceVolume? get deviceVolume {
    final data = volume;
    final level = data['current'],
        low = data['minimum'],
        high = data['maximum'];
    final token = data['levelToken'], output = state['outputRevision'];
    if (!can('canAdjustVolume') ||
        data['verified'] != false ||
        level is! int ||
        low is! int ||
        high is! int ||
        low < 0 ||
        high > 0x7fffffff ||
        high <= low ||
        level < low ||
        level > high ||
        token is! String ||
        token.trim().isEmpty ||
        token.length > 64 ||
        output is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(output)) {
      return null;
    }
    return (level: level, minimum: low, maximum: high, token: token);
  }

  bool get canSetLevel =>
      _volumeReady && action('canAdjustVolume') && deviceVolume != null;

  Future<bool> setVolumeLevel(
    int target, {
    required Object gesture,
    bool confirmIncrease = false,
  }) async {
    final value = deviceVolume;
    if (value == null ||
        !canSetLevel ||
        !identical(gesture, _volumeGesture) ||
        target < value.minimum ||
        target > value.maximum ||
        target == value.level ||
        (target - value.level > 5 && !confirmIncrease)) {
      return false;
    }
    return command('ADJUST_VOLUME', {
      'targetVolume': target,
      'expectedVolume': value.level,
      'levelToken': value.token,
      if (confirmIncrease) 'confirmIncrease': true,
    }, 'canAdjustVolume');
  }

  bool volumeStepAvailable(int delta) {
    if (!_volumeReady ||
        !action('canAdjustVolume') ||
        volume['verified'] != true ||
        !{-1, 1}.contains(delta) ||
        textValue(volume['profileId']).isEmpty) {
      return false;
    }
    final current = volume['current'],
        low = volume['verifiedMinimum'],
        high = volume['verifiedMaximum'];
    return current is int &&
        low is int &&
        high is int &&
        low <= current &&
        current <= high &&
        current + delta >= low &&
        current + delta <= high;
  }

  Future<void> adjustVolume(int delta, {Object? gesture}) async {
    if (!_foreground ||
        (gesture != null && !identical(gesture, _volumeGesture)) ||
        !volumeStepAvailable(delta)) {
      return;
    }
    await command('ADJUST_VOLUME', {
      'delta': delta,
      'expectedVolume': volume['current'],
      'profileId': volume['profileId'],
    }, 'canAdjustVolume');
  }

  bool get assisted =>
      library['uiAssisted'] == true || caps['browseMode'] == 'ui-assisted';
  bool get assistedReady => can(
    caps['browseMode'] == 'ui-assisted' ? 'canBrowse' : 'canBrowseFolders',
  );
  String get browseExplanation => currentAppUnavailable
      ? (availableSources.isEmpty
            ? 'Enable a supported music app on the player, then refresh.'
            : 'Choose an available music app above.')
      : textValue(caps['uiBrowseReason'] ?? caps['reason']);
  bool _dispatchingBrowse = false;
  String _requestedSection = '';
  String? get appleLoadingLabel {
    if (!appleLibrary || !libraryLoading || appending) return null;
    if (_startingApple != null && can('appleSessionPending')) {
      return 'Starting Apple Music…';
    }
    if (_requestedSection == _LibraryRun.searchSongs) {
      return 'Searching downloaded songs…';
    }
    return appleSections.contains(_requestedSection)
        ? 'Opening $_requestedSection…'
        : 'Opening Apple Music…';
  }

  bool get libraryLoading =>
      _dispatchingBrowse || appending || library['loading'] == true;
  bool get libraryInvalidated =>
      _run?.expired == true || library['invalidated'] == true;
  bool _mangoStopped = false;
  bool get offerLocalFolders =>
      _mangoStopped &&
      can('canBrowse') &&
      can('canBrowseFolders') &&
      state['source'] == 'com.ibasso.music' &&
      {1, 7}.contains(state['playbackState']) &&
      !assisted &&
      !libraryInvalidated;
  Future<void> localFolders(String expectedScope) async {
    if (!offerLocalFolders ||
        scope != expectedScope ||
        libraryLoading ||
        busy) {
      return;
    }
    _parents.clear();
    await _browse({'parent': 'mango-ui:root'});
  }

  String get libraryRecovery => libraryInvalidated && hasLibraryChoices
      ? (state['source'] == appleMusic
            ? appleLibrary
                  ? 'Page expired. Reload $recoverySection.'
                  : 'Reopen Apple Music for fresh tracks.'
            : hasMusicFolder
            ? 'Reopen Music for fresh tracks.'
            : 'Reopen Mango for fresh tracks.')
      : libraryInvalidated
      ? 'Page expired. Tap Browse source library.'
      : '';
  String? get currentParent => textValue(library['requestedParent']).isEmpty
      ? null
      : textValue(library['requestedParent']);
  bool get canGoBack =>
      assisted ? textValue(library['backId']).isNotEmpty : _parents.isNotEmpty;
  int get page => library['page'] is num ? (library['page'] as num).toInt() : 0;
  int? get nextPage =>
      library['nextPage'] is num ? (library['nextPage'] as num).toInt() : null;

  Future<void> start() async {
    if (bridge is NativeBridge) {
      unawaited(
        covers.start().then((_) {
          if (!_disposed && covers.length > 0) notifyListeners();
        }),
      );
    }
    final before = _nativeEvents;
    _subscription = bridge.events.listen(
      accept,
      onError: (Object issue) => _bridgeFailed(issue),
    );
    try {
      final initial = await bridge.call('snapshot');
      if (_nativeEvents == before) accept(initial);
    } catch (issue) {
      if (_nativeEvents == before) _bridgeFailed(issue);
    }
  }

  void accept(dynamic raw) {
    if (_disposed) return;
    if (raw is Map && raw['kind'] == 'mangoTime') {
      _acceptTimer(raw);
      return;
    }
    _nativeEvents++;
    try {
      final data = object(raw is String ? jsonDecode(raw) : raw);
      if (data['bridgeVersion'] != 1 ||
          data['authorized'] is! bool ||
          data['status'] is! String) {
        throw const FormatException('Incompatible native bridge');
      }
      // A queued snapshot from before Disconnect cannot grant control
      // while the native service is retiring the connection.
      if (_cancelling && data['authorized'] == true) return;
      final version = textValue(data['remoteVersion']);
      final build = textValue(data['remoteBuild']);
      if (RegExp(r'^[0-9]{1,5}(\.[0-9]{1,5}){1,2}$').hasMatch(version) &&
          RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(build)) {
        remoteRelease = 'Remote $version · Build $build';
      }
      final previousScope = scope;
      final previousPage = _emptyAppleTarget;
      final previousPlayer = _coverScope;
      final previousOutput = state['outputRevision'];
      final previousApps = _appChoices;
      final previousTarget = _transportTarget;
      final previousSong = _lyricIdentity;
      // A local read can start before the player supplies usable timing.
      // Only a first clock on the identical file may complete this reader.
      final awaitingClock =
          _lyricRequest != null &&
              !_requestedPanel &&
              _filePicker == null &&
              _versionRead == null &&
              state['lyricsClockKey'] == null &&
              musicLyricsKey.isNotEmpty
          ? _lyricFileIdentity
          : null;
      final previousPosition = state['position'];
      final previousSpeed = state['playbackSpeed'];
      final previousDuration = state['duration'];
      final previousArtKey = state['artworkKey'];
      final previousVolume = _volumeTarget;
      final previousPanel = _browsingVolume == null ? null : _browsingOutput;
      final couldAdjust = _volumeReady && !mutationPending;
      final previousQueue = _queueTarget;
      final previousRows = queue;
      final wasAuthorized = authorized;
      if (wasAuthorized && data['authorized'] == false) {
        _rememberInterruptedSection();
        _rememberFolder();
      }
      final received = object(data['library']);
      state = object(data['state']);
      authorized = data['authorized'] == true;
      liveLyricKey = authorized ? textValue(data['liveLyricKey']) : '';
      controlRequestAvailable =
          !authorized &&
          !_cancelling &&
          data['controlRequestAvailable'] == true;
      connectionSetup = object(data['connectionSetup']);
      // Progress belongs to the same attempt. Retire a held Cancel, tab
      // or Disconnect across an authorization or player change.
      if (wasAuthorized != authorized || previousPlayer != _coverScope) {
        _connectionGesture = Object();
      }
      mutationPending = data['mutationPending'] == true;
      _volumeReadPending = data['volumeReadPending'] == true;
      _stateReadPending = data['stateReadPending'] == true;
      _acceptVolumeSample(textValue(data['stateSampleId']));
      status = data['status'];
      sources = objects(data['sources']);
      devices = objects(data['devices']);
      final reset =
          previousScope != scope ||
          previousPlayer != _coverScope ||
          !wasAuthorized ||
          !authorized ||
          _cancelling;
      if (_browsingVolume != null &&
          (reset ||
              previousPanel == null ||
              previousPanel != _browsingOutput)) {
        _browsingVolume = null;
      }
      if (reset || previousTarget != _transportTarget) {
        _transportGesture = Object();
      }
      if (reset ||
          couldAdjust != (_volumeReady && !mutationPending) ||
          previousSong != _lyricIdentity ||
          previousOutput != state['outputRevision'] ||
          previousVolume != _volumeTarget) {
        _volumeGesture = Object();
      }
      if (reset ||
          previousOutput != state['outputRevision'] ||
          previousApps != _appChoices) {
        _retirePlaybackGestures();
      }
      if (mutationPending) _navigation = null;
      if (reset) {
        _resetSection(received);
        _parents.clear();
        _clearList();
        _finishQueueRead();
        _cancelQueueUpdate();
        _requestedAppleRevision = null;
        if (!authorized || _cancelling) _libraryIntent = false;
        _queueIntent = false;
      }
      final clockArrived =
          awaitingClock != null &&
          awaitingClock == _lyricFileIdentity &&
          RegExp(r'^[0-9a-f]{64}$').hasMatch(lyricClockKey);
      if (reset ||
          (previousSong != _lyricIdentity && !clockArrived) ||
          ((_filePicker == null || _foreground) &&
              _lyricTrack != lyricViewKey)) {
        dismissLyrics(notify: false);
      }
      _mangoStopped = data['mangoStopped'] == true;
      if (reset || !can('canReadCovers')) {
        _endCoverRead();
        _previewPages = null;
        _coverSearch = null;
        _cancelCoverBatch();
        _clearSelectionArt();
        _thumbRevision = null;
        _collectionCover = null;
      }
      final nextLibrary = Json.of(received)..remove('thumb');
      if (nextLibrary['items'] is List) {
        nextLibrary['items'] = objects(nextLibrary['items'])
          ..forEach((row) => row.remove('thumb'));
      }
      if (reset) _checkFolderReturn(nextLibrary);
      _acceptLibrary(nextLibrary);
      if (_folderQuery != null && !canSearchFolder) _clearFolderSearch();
      if (savingSection && (mutationPending || !_coverSection)) {
        _cancelCoverBatch();
      }
      // Rejected continuations must never replace a previously saved image.
      if (identical(library, nextLibrary) &&
          _run?.assisted == true &&
          !libraryInvalidated) {
        _readCovers(received);
      }
      _coverBatchRead?.observe(this, nextLibrary);
      final previousRevision = queueRevision;
      final previousTotal = queueTotal;
      _acceptQueue(data, reset);
      if (!identical(previousRows, queue)) _indexQueue();
      final replacedRows =
          !identical(previousRows, queue) &&
          (previousRows.length > queue.length ||
              previousRows.asMap().entries.any(
                (e) =>
                    !identical(e.value, queue[e.key]) &&
                    !mapEquals(e.value, queue[e.key]),
              ));
      if (reset || previousQueue != _queueTarget || replacedRows) {
        _queueGesture = Object();
      }
      if (reset ||
          previousRevision != queueRevision ||
          previousTotal != queueTotal ||
          replacedRows ||
          queueLocation == null) {
        _clearQueueSearch();
      }
      if ((_reading?.songReturn != null ||
              _reading?.playlistReturnIndex != null ||
              _reading?.verifyPlaylist == true) &&
          (mutationPending ||
              !canWake ||
              !can('canPlayItem') ||
              !appleLibrary)) {
        _expireList();
      }
      if (_run?.checkOnly == true &&
          (!canWake || !can('canPlayItem') || !appleLibrary)) {
        _expireList();
      }
      if (locating &&
          (mutationPending ||
              !can('canBrowse') ||
              libraryInvalidated ||
              (assisted && !assistedReady) ||
              !currentMusicReady)) {
        _cancelFind();
      }
      final selection = _selection;
      if (selection != null &&
          (!mutationPending ||
              !authorized ||
              previousScope != scope ||
              (selection.queue
                  ? queueRevision != selection.revision
                  : libraryInvalidated ||
                        textValue(library['revision']) !=
                            selection.revision))) {
        _selection = null;
      }
      _matchRowArt(textValue(data['stateSampleId']));
      final encoded = data['artworkBase64'];
      // A metadata-only snapshot must not blank a previously verified image.
      // Explicit invalid bytes, a new player, or a changed key still retire it.
      if (reset ||
          previousArtKey != state['artworkKey'] ||
          (encoded != null && encoded != '' && encoded != _playbackEncoding)) {
        _playbackArt = null;
        _playbackEncoding = null;
        if (authorized &&
            encoded is String &&
            encoded.length <= 65536 &&
            encoded.isNotEmpty) {
          try {
            final bytes = base64Decode(encoded);
            if (bytes.isNotEmpty &&
                sha256.convert(bytes).toString() == state['artworkKey']) {
              // Keep the same image provider across identical native snapshots.
              _playbackArt = bytes.asUnmodifiableView();
              _playbackEncoding = encoded;
            }
          } on FormatException {
            // Keep a corrupt transfer out of both display and cache.
          }
        }
      }
      error = null;
      if (previousPage != _emptyAppleTarget) _emptyLocation = Object();
      _checkLibrarySwitch();
      _checkAppleStart();
      _checkQueueChange();
      final previousReading = mangoTimer.value;
      // Mango can repeat the same clamped end on a refresh after its screen
      // sleeps. Keep an established correction for the cues only. A different
      // raw position (e.g. a seek) must win once the direct reading is stale.
      final repeatedEnd =
          previousPosition == previousDuration &&
          previousPosition == state['position'] &&
          previousDuration == state['duration'] &&
          previousSpeed == state['playbackSpeed'] &&
          previousSong == _lyricIdentity;
      progress.accept(
        state: state,
        sampleId: textValue(data['stateSampleId']),
        ageMs: data['stateAgeMs'],
        authorized: authorized,
        keepMangoClock:
            data['mangoTimeDirect'] == true &&
            previousReading != null &&
            (!previousReading.stale || repeatedEnd) &&
            previousReading.key == lyricClockKey &&
            state['playbackState'] == 3 &&
            previousScope == scope &&
            previousPlayer == _coverScope,
      );
      _directTimer = data['mangoTimeDirect'] == true;
      _timerSample = textValue(data['stateSampleId']);
      if (!_canReadTimer ||
          previousScope != scope ||
          previousPlayer != _coverScope ||
          mangoTimer.value?.key != lyricClockKey) {
        _clearTimerReading();
      }
      notifyListeners();
    } catch (issue) {
      _bridgeFailed(issue);
    }
  }

  void _retireConnection() {
    _clearTimerReading();
    _timerSample = '';
    _endCoverRead();
    _playbackEncoding = null;
    _playbackArt = null;
    _interruptedFolder = null;
    _forgetAppleStart();
    cancelLibrarySwitch();
    _clearQueueSearch();
    _clearList();
    _finishQueueRead();
    _cancelQueueUpdate();
    _libraryIntent = _queueIntent = false;
    dismissLyrics(notify: false);
    authorized = false;
    _acceptVolumeSample('');
    _volumeReadPending = _stateReadPending = false;
    _browsingVolume = null;
    _volumeGesture = Object();
    _transportGesture = Object();
    _queueGesture = Object();
    _retirePlaybackGestures();
    liveLyricKey = '';
    controlRequestAvailable = false;
    _connectionGeneration++;
    _connectionGesture = Object();
    _dispatchingConnection = false;
    _dispatchingControl = false;
    progress.invalidate();
    mutationPending = false;
    _selection = null;
    _nativeQueueLoading = false;
    _parents.clear();
  }

  void _bridgeFailed(Object issue) {
    if (_disposed) return;
    _nativeEvents++;
    _retireConnection();
    connectionSetup = {...connectionSetup, 'phase': 'failed'};
    error = issue is PlatformException
        ? issue.message
        : 'Connection data could not be read. Reopen the remote.';
    notifyListeners();
  }

  Future<bool> invoke(String method, [Json args = const {}]) async {
    try {
      await bridge.call(method, args);
      if (!_disposed) {
        error = null;
        notifyListeners();
      }
      return true;
    } catch (issue) {
      if (!_disposed) {
        error = issue is PlatformException
            ? issue.message
            : 'Action interrupted. Refresh before retrying.';
        notifyListeners();
      }
      return false;
    }
  }

  /// Explicit troubleshooting action; never changes playback or connection state.
  Future<void> exportDiagnostics() async {
    if (_disposed || exportingDiagnostics) return;
    exportingDiagnostics = true;
    diagnosticsNotice = null;
    notifyListeners();
    try {
      final message = await bridge.call('exportDiagnostics');
      if (message is! String || message.trim().isEmpty) {
        throw StateError('Missing export result');
      }
      if (!_disposed) diagnosticsNotice = message;
    } catch (issue) {
      if (!_disposed) {
        diagnosticsNotice = issue is PlatformException && issue.message != null
            ? issue.message
            : 'Could not prepare the connection report. Try again.';
      }
    } finally {
      exportingDiagnostics = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> requestControl() async {
    if (_disposed || !canRequestControl) return;
    // Consume the proposal before waiting for the bridge. Only a fresh
    // native event can confirm control or present another offer.
    final ticket = ++_connectionGeneration;
    _dispatchingConnection = false;
    final before = _nativeEvents;
    controlRequestAvailable = false;
    _dispatchingControl = true;
    error = null;
    notifyListeners();
    try {
      await bridge.call('requestControl');
    } catch (_) {
      if (!_disposed &&
          ticket == _connectionGeneration &&
          before == _nativeEvents) {
        connectionSetup = {...connectionSetup, 'phase': 'failed'};
        error = 'Switch interrupted. Tap Connect to check who has control.';
      }
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingControl = false;
        notifyListeners();
      }
    }
  }

  void setForeground(bool value) {
    if (!_foreground && value && _volumeSample.isNotEmpty) {
      // Native resume asks for GET_STATE. Cached background samples must
      // not arm the slider, even if the route and level look unchanged.
      _waitingForLevelAfter = _volumeSample;
      _finishVolumeReceipt();
    }
    if (_foreground && !value) {
      _readerLifetime = Object();
      _endCoverRead();
      _coverSearch = null;
      _emptyLocation = Object();
      _clearQueueSearch();
      _clearFolderSearch();
      _transportGesture = Object();
      _browsingVolume = null;
      _volumeGesture = Object();
      _retirePlaybackGestures();
    }
    _foreground = value;
    if (!value) _clearTimerReading();
    if (value && _filePicker != null) {
      if (_lyricTrack != lyricViewKey) dismissLyrics(notify: false);
      _resumePicker();
    }
    if (!value && _playingRow != null) _clearSelectionArt();
    if (value && _tab == 3) _checkCovers();
    if (!value) {
      _cancelQueueUpdate();
      _forgetAppleStart();
      _cancelCoverBatch();
      if (_filePicker == null) {
        dismissLyrics(notify: false);
      } else {
        lyricLookup.cancel();
        _lyrics = {'code': 'PHONE_ONLY'};
      }
      _cancelFind();
      cancelLibrarySwitch();
      _libraryIntent = _queueIntent = false;
    }
    progress.setForeground(value);
    if (!_disposed) notifyListeners();
  }

  Future<void> requestPermissions({required bool apple}) async {
    try {
      final granted = await bridge.call('permissions');
      if (!_disposed) {
        error = granted == true
            ? null
            : apple
            ? 'Allow Bluetooth access for DX340 Remote in iPhone Settings, then return to Setup.'
            : 'Allow Nearby Devices access in Android Settings, then return to Setup.';
        notifyListeners();
      }
    } catch (issue) {
      if (!_disposed) {
        error =
            'Permission request interrupted. Return to Setup and try again.';
        notifyListeners();
      }
    }
  }

  Future<void> connectPlayer({required bool apple, bool choose = false}) async {
    if (_disposed ||
        _cancelling ||
        _dispatchingConnection ||
        connectionInProgress ||
        controlRequestAvailable ||
        busy ||
        (authorized && !choose)) {
      return;
    }
    _interruptedSection = null;
    _interruptedFolder = null;
    final ticket = ++_connectionGeneration;
    final wasAuthorized = authorized;
    final initialPhase = connectionSetup['phase'];
    _dispatchingConnection = true;
    error = null;
    notifyListeners();
    try {
      final granted = await bridge.call('permissions');
      if (_disposed || ticket != _connectionGeneration) return;
      if (authorized != wasAuthorized ||
          controlRequestAvailable ||
          busy ||
          (connectionSetup['phase'] != initialPhase &&
              !{
                'permission',
                'idle',
                'failed',
              }.contains(connectionSetup['phase']))) {
        return;
      }
      if (granted != true) {
        connectionSetup = {...connectionSetup, 'phase': 'permission'};
        error = apple
            ? 'Allow Bluetooth access in Settings, then tap Connect.'
            : 'Allow Nearby Devices access in Settings, then tap Connect.';
        return;
      }
      await bridge.call(choose ? 'searchPlayers' : 'connectPlayer');
    } catch (issue) {
      if (!_disposed && ticket == _connectionGeneration) {
        connectionSetup = {...connectionSetup, 'phase': 'failed'};
        error = issue is PlatformException
            ? issue.message
            : 'Connection interrupted. Tap Connect to try again.';
      }
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingConnection = false;
        notifyListeners();
      }
    }
  }

  Future<void> selectDiscovered(String id) async {
    if (_disposed ||
        _cancelling ||
        _dispatchingConnection ||
        authorized ||
        controlRequestAvailable ||
        !{'searching', 'choosing'}.contains(connectionPhase) ||
        id.isEmpty ||
        !devices.any((device) => device['id'] == id)) {
      return;
    }
    _interruptedSection = null;
    _interruptedFolder = null;
    final ticket = ++_connectionGeneration;
    _dispatchingConnection = true;
    notifyListeners();
    try {
      await invoke('connect', {'id': id});
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingConnection = false;
        notifyListeners();
      }
    }
  }

  Future<void> cancelConnection() async {
    if (_disposed || _cancelling) return;
    _cancelling = true;
    _nativeEvents++;
    _retireConnection();
    connectionSetup = {
      ...connectionSetup,
      'phase': 'idle',
      'resumeOnOpen': false,
    };
    notifyListeners();
    try {
      if (!await invoke('disconnect') && !_disposed) {
        connectionSetup = {...connectionSetup, 'phase': 'failed'};
        error = 'Could not confirm disconnection. Check the player connection.';
      }
    } finally {
      _cancelling = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> command(
    String type, [
    Json args = const {},
    String? capability,
  ]) async {
    if ((type == 'PLAY_ITEM' && library.containsKey('playlistCheckRevision')) ||
        !authorized ||
        _cancelling ||
        (currentAppUnavailable &&
            type != 'GET_STATE' &&
            type != 'SELECT_SOURCE') ||
        (type == 'SELECT_SOURCE' && !canChooseApp(textValue(args['source']))) ||
        (capability != null && !can(capability))) {
      return false;
    }
    final mutation = !{'GET_STATE', 'GET_QUEUE'}.contains(type);
    if (mutation && busy) return false;
    if (type == 'ADJUST_VOLUME' && !_volumeReady) return false;
    final queueToken = type == 'PLAY_QUEUE_ITEM' ? _queueGesture : null;
    final transport = switch (type) {
      'SET_PLAYING' ||
      'NEXT' ||
      'PREVIOUS' ||
      'PLAY_ADJACENT' ||
      'SEEK' => _transportGesture,
      _ => null,
    };
    final bindOutput = switch (type) {
      'ADJUST_VOLUME' => args.containsKey('targetVolume'),
      'SET_PLAYING' => args['playing'] != false,
      'PLAY_ITEM' ||
      'PLAY_QUEUE_ITEM' ||
      'PLAY_ADJACENT' ||
      'NEXT' ||
      'PREVIOUS' ||
      'SEEK' => true,
      _ => false,
    };
    final output = _playbackGesture;
    final volumeToken = type == 'ADJUST_VOLUME' ? _volumeGesture : null;
    if (bindOutput && state.containsKey('outputRevision')) {
      final revision = state['outputRevision'];
      if (revision is! String ||
          !RegExp(r'^[0-9a-f]{32}$').hasMatch(revision)) {
        error = 'Check the audio output. Refresh the player.';
        notifyListeners();
        return false;
      }
      args = {...args, 'outputRevision': revision};
    }
    if (mutation) {
      _forgetAppleStart();
      _cancelCoverBatch();
      _dispatchingMutation = true;
      _selection = null;
      if (const {
        'PLAY_ITEM',
        'PLAY_QUEUE_ITEM',
        'PLAY_ADJACENT',
        'NEXT',
        'PREVIOUS',
        'SELECT_SOURCE',
      }.contains(type)) {
        _clearSelectionArt();
      }
      if (type == 'PLAY_ITEM' || type == 'PLAY_QUEUE_ITEM') {
        _beforeSelection = lyricsKey;
        _selection = (
          queue: type == 'PLAY_QUEUE_ITEM',
          revision: textValue(args['revision']),
          id: textValue(args['item']),
        );
      }
      notifyListeners();
    }
    try {
      if (transport != null && !currentTransport(transport)) return false;
      if (queueToken != null && !identical(queueToken, _queueGesture)) {
        return false;
      }
      if (bindOutput && !identical(output, _playbackGesture)) return false;
      if (volumeToken != null) {
        if (!_volumeReady ||
            mutationPending ||
            !identical(volumeToken, _volumeGesture)) {
          return false;
        }
        _waitingForLevelAfter = _volumeSample;
        // A lost bridge event must not leave the lyrics reader stuck.
        // After the native action deadline, offer a manual read only.
        _volumeReceipt = Timer(const Duration(seconds: 13), () {
          _volumeReceipt = null;
          if (!_disposed) notifyListeners();
        });
        _volumeGesture = Object();
      }
      final sent = await invoke('send', {'type': type, 'args': args});
      if (!sent &&
          volumeToken != null &&
          !_disposed &&
          _foreground &&
          authorized &&
          !_cancelling &&
          !mutationPending &&
          _waitingForLevelAfter != null) {
        // A rejected method call may have no corresponding native reply.
        // Ask only for the current state. Never resubmit a level.
        _finishVolumeReceipt();
        await command('GET_STATE');
      }
      return sent;
    } finally {
      if (mutation) {
        _dispatchingMutation = false;
        if (!_disposed) _checkQueueChange();
        // The method reply can arrive before its event-channel snapshot.
        // Hide the marker while idle. The next idle snapshot or new command
        // retires its identity even if the player never starts this request.
        if (error != null) _selection = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  /// Sync navigation after restoration without replaying an action.
  void restoreTab(int index) {
    if (_tab == index || index < 0 || index > 3) return;
    _endCoverRead();
    _coverSearch = null;
    _emptyLocation = Object();
    _interruptedFolder = null;
    _browsingVolume = null;
    _volumeGesture = Object();
    _clearQueueSearch();
    _clearFolderSearch();
    _cancelQueueUpdate();
    _forgetAppleStart();
    _cancelCoverBatch();
    dismissLyrics(notify: false);
    _cancelFind();
    cancelLibrarySwitch();
    _libraryIntent = _queueIntent = false;
    _tab = index;
  }

  /// A deliberate tab tap may open the selected library. Assisted Apple
  /// requires the player's explicit wake option and section support.
  Future<void> enterTab(int index) async {
    if (_tab != index) {
      _endCoverRead();
      _coverSearch = null;
      _emptyLocation = Object();
      _interruptedFolder = null;
      _browsingVolume = null;
      _volumeGesture = Object();
      _clearQueueSearch();
      _clearFolderSearch();
      _cancelQueueUpdate();
      _forgetAppleStart();
      _cancelCoverBatch();
      dismissLyrics(notify: false);
      _cancelFind();
      _libraryIntent = _queueIntent = false;
      _tab = index;
    }
    if (index != 1) cancelLibrarySwitch();
    if (index == 3 && _foreground) _checkCovers();
    if (index == 2 && authorized) _queueIntent = true;
    if (!authorized || busy || !_foreground) return;
    // A failed folder request leaves an empty native list. A deliberate
    // Library tap can read that section again without sending a cached
    // parent, song, page or revision. A new player starts with Playlists.
    if (index == 1 &&
        appleLibrary &&
        (libraryInvalidated || library.isEmpty) &&
        canWake &&
        assistedReady &&
        !libraryLoading) {
      await openSection(recoverySection);
    } else if (index == 1 &&
        (library.isEmpty || (directMusic && libraryInvalidated)) &&
        !appleLibrary &&
        caps['browseMode'] == 'direct') {
      await _openingPage();
    } else if (index == 2 &&
        (queueChanged ||
            (queue.isEmpty && queuePage.isEmpty && queueRevision.isEmpty))) {
      await readQueue();
    }
  }

  // A programmatic return to the top must not page the player, even if
  // a near-end read was scheduled in the same frame. A deliberate cover
  // download keeps its own request for more pages.
  void pauseLibraryPaging(Object location) {
    if (!savingSection && identical(location, listLocation)) {
      _libraryIntent = false;
    }
  }

  // A real scroll can resume loading after the app returns. Restoring a tab
  // or receiving a connection snapshot alone cannot open an assisted source.
  void userScrolled(int tab) {
    if (!_foreground || _tab != tab || !authorized || _cancelling) return;
    if (tab == 1 && !libraryInvalidated) _libraryIntent = true;
    if (tab == 2) _queueIntent = true;
  }

  Future<bool> _browse([
    Json args = const {},
    _SongCoverSearch? coverSearch,
  ]) async {
    if (_dispatchingBrowse) return false;
    if (_run != null || (appleLibrary && libraryInvalidated)) library = {};
    _clearList();
    _coverSearch = coverSearch;
    _libraryIntent = _foreground && _tab == 1;
    _forgetAppleStart();
    final section = textValue(args['section']);
    _requestedSection = args['songQuery'] == ''
        ? 'Songs'
        : args.containsKey('songQuery')
        ? _LibraryRun.searchSongs
        : section;
    final epoch = textValue(state['sourceEpoch']);
    if (_libraryIntent &&
        appleLibrary &&
        canWake &&
        assistedReady &&
        can('appleSessionPending') &&
        appleSections.contains(section) &&
        args.length == 1 &&
        _coverScope.isNotEmpty &&
        epoch.isNotEmpty) {
      _startingApple = (
        from: epoch,
        player: _coverScope,
        section: section,
        age: Stopwatch()..start(),
      );
    }
    _dispatchingBrowse = true;
    notifyListeners();
    try {
      final sent = await _requestBrowse(args);
      if (!sent) {
        _coverSearch = null;
        _forgetAppleStart();
      }
      return sent;
    } finally {
      _dispatchingBrowse = false;
      if (_appleRestartReady) _checkAppleStart();
      if (!_disposed) notifyListeners();
    }
  }

  // Search is a view of one live, direct Music folder. The query never
  // crosses the bridge. Additional pages use the normal checked read path.
  String? _folderQuery;
  Timer? _folderDelay;
  Object? _folderScan;
  // A different output revokes a tap, but it should not scroll the results.
  Object _folderFilter = Object();
  Object get folderFilter => _folderFilter;
  bool get canSearchFolder {
    if (musicFolderLocation == null || !fromBeginning) return false;
    final total = library['total'];
    final loaded = libraryRows.length;
    return total is int &&
        loaded > 0 &&
        total <= 10000 &&
        (listHasMore ? loaded < total : loaded == total);
  }

  bool get searchingFolder => _folderQuery != null && canSearchFolder;
  bool get readingFolderNames => _folderScan != null;
  String get folderQuery => _folderQuery ?? '';
  static const _searchPageLimit = 4;

  bool _currentFolder(Object location) =>
      !_disposed &&
      _foreground &&
      _tab == 1 &&
      canSearchFolder &&
      identical(location, musicFolderLocation);

  void _clearFolderSearch() {
    if (_folderQuery == null) return;
    _folderDelay?.cancel();
    _folderDelay = null;
    _folderScan = null;
    _folderQuery = null;
    _folderFilter = Object();
    _run?.gesture = Object();
    _libraryIntent = false;
    _cancelFind();
  }

  void startFolderSearch(Object location) {
    if (!_currentFolder(location) || searchingFolder || !canNavigateLibrary) {
      return;
    }
    _folderFilter = Object();
    _run!.gesture = Object();
    _libraryIntent = false;
    _folderQuery = '';
    notifyListeners();
  }

  void closeFolderSearch(Object location) {
    if (!_currentFolder(location) || !searchingFolder) return;
    _clearFolderSearch();
    notifyListeners();
  }

  void editFolderSearch(Object location, String value) {
    if (!_currentFolder(location) ||
        !searchingFolder ||
        value == _folderQuery) {
      return;
    }
    _clearFolderSearch();
    _folderQuery = value;
    final gesture = listIdentity!;
    if (value.trim().isNotEmpty && listHasMore && !busy) {
      _folderDelay = Timer(const Duration(milliseconds: 400), () {
        unawaited(readFolderNames(location, gesture));
      });
    }
    notifyListeners();
  }

  Future<void> readFolderNames(Object location, Object gesture) async {
    bool current() =>
        _currentFolder(location) &&
        identical(listIdentity, gesture) &&
        folderQuery.trim().isNotEmpty &&
        !busy &&
        listHasMore;
    if (!current() || readingFolderNames) return;
    _folderDelay?.cancel();
    final ticket = _folderScan = Object();
    try {
      for (
        var i = 0;
        i < _searchPageLimit && current() && identical(ticket, _folderScan);
        i++
      ) {
        final pending = _reading;
        if (pending != null) notifyListeners();
        if (!current() || !identical(ticket, _folderScan)) return;
        final read =
            pending?.result.future ??
            _moveList(
              _run!,
              forward: true,
              stillRequested: () => identical(ticket, _folderScan) && current(),
            );
        if (!await read) return;
      }
    } finally {
      if (identical(_folderScan, ticket)) {
        _folderScan = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  // Direct Music folders use opaque directory handles scoped to this source.
  // Never pass a stale page, assisted action or file handle to a refresh.
  Object? get musicFolderLocation {
    final run = _run;
    if (run == null ||
        run.scope != scope ||
        run.assisted ||
        !musicPage ||
        assisted ||
        libraryInvalidated ||
        !can('canBrowse') ||
        !can('canBrowseMusicFolder') ||
        caps['browseMode'] != 'direct' ||
        state['source'] != mango ||
        library['scopeSource'] != mango ||
        textValue(state['sourceEpoch']).isEmpty ||
        library['scopeEpoch'] != state['sourceEpoch'] ||
        library['revision'] != state['sourceEpoch']) {
      return null;
    }
    final folder = run.continuation;
    if (folder == 'music:root') {
      return run.parent.isEmpty || run.parent == folder ? run.location : null;
    }
    const prefix = 'music:folder:';
    return folder == run.parent &&
            folder.startsWith(prefix) &&
            folder.length > prefix.length
        ? run.location
        : null;
  }

  Future<void> reloadMusicFolder(Object location) async {
    if (_disposed ||
        !_foreground ||
        _tab != 1 ||
        busy ||
        libraryLoading ||
        !identical(location, musicFolderLocation)) {
      return;
    }
    final folder = _run!.continuation;
    if (folder == 'music:root') {
      await root();
    } else {
      // Keep the back stack. This read replaces the list at page zero.
      await _browse({'parent': folder});
    }
  }

  Future<void> root() async {
    if (!can('canBrowse') || libraryLoading || busy) return;
    _parents.clear();
    _collectionCover = null;
    await _browse();
  }

  Future<void> open(Json item, {String? revision, String? sourceScope}) async {
    if (!can('canBrowse') ||
        libraryLoading ||
        libraryInvalidated ||
        busy ||
        item['browsable'] != true) {
      return;
    }
    final id = textValue(item['id']);
    if (id.isEmpty) return;
    if (revision != null &&
        (sourceScope != scope ||
            revision != textValue(library['revision']) ||
            !(_run != null && !_run!.assisted
                    ? _run!.rows
                    : objects(library['items']))
                .any(
                  (current) =>
                      current['id'] == id &&
                      current['title'] == item['title'] &&
                      current['browsable'] == true,
                ))) {
      return;
    }
    if ((assisted || item['uiAssisted'] == true) && !assistedReady) return;
    if (!assisted && item['uiAssisted'] != true) {
      final run = _run;
      _parents.add(
        run == null
            ? (currentParent, page)
            : (run.parent.isEmpty ? null : run.parent, run.startPage),
      );
    }
    if (appleLibrary) {
      // A restored section might never have been opened by this instance.
      // Only remember the category, never a target to replay after failure.
      _lastSection = recoverySection;
      _collectionCover = {
        'title': item['title'],
        if (appleSection == 'Playlists' && fromBeginning) 'playlistPage': page,
        'artist': item['subtitle'],
        'id': id,
        'section': appleSection,
        'thumbKey': item['thumbKey'],
        'slot': _previewSlot(item),
      };
    }
    await _browse({'parent': id});
  }

  Future<void> back() async {
    if (!canGoBack ||
        !can('canBrowse') ||
        !canNavigateLibrary ||
        libraryInvalidated ||
        (assisted && !assistedReady)) {
      return;
    }
    if (appending) {
      return _afterPage('parent folder', back);
    }
    if (_run?.checkOnly == true) return openSection('Playlists');
    _collectionCover = null;
    final (parent, previousPage) = assisted
        ? (textValue(library['backId']), 0)
        : _parents.removeLast();
    await _browse({
      'parent': parent == null || parent.isEmpty ? null : parent,
      if (previousPage > 0) 'page': previousPage,
    });
  }

  Future<void> more(int page) async {
    if (!can('canBrowse') ||
        _run?.checkOnly == true ||
        libraryLoading ||
        libraryInvalidated ||
        busy ||
        page < 0 ||
        (assisted && !assistedReady)) {
      return;
    }
    await _browse({
      'parent': assisted ? library['parent'] : currentParent,
      'page': page,
    });
  }

  Future<void> playItem(
    Json item, {
    required String revision,
    required String sourceScope,
  }) async {
    if (libraryLoading ||
        _run?.checkOnly == true ||
        !currentMusicReady ||
        libraryInvalidated ||
        revision.isEmpty ||
        revision != textValue(library['revision']) ||
        sourceScope != scope ||
        !(_run != null && !_run!.assisted
                ? _run!.rows
                : objects(library['items']))
            .any(
              (current) =>
                  current['id'] == item['id'] &&
                  current['title'] == item['title'] &&
                  current['playable'] == true,
            ) ||
        item['playable'] != true ||
        ((assisted || item['uiAssisted'] == true) && !assistedReady)) {
      return;
    }
    await command('PLAY_ITEM', {
      'item': item['id'],
      'revision': revision,
    }, 'canPlayItem');
  }

  Future<void> playQueue(
    Json item, {
    required String revision,
    Object? gesture,
  }) async {
    if (queueLoading ||
        (gesture != null &&
            (!identical(gesture, _queueGesture) ||
                !_foreground ||
                _tab != 2)) ||
        queueRevision.isEmpty ||
        revision != queueRevision) {
      return;
    }
    final index = _queueIndex[item['id']] ?? -1;
    if (!canSelectQueueRow(index) ||
        queue[index]['title'] != item['title'] ||
        queue[index]['mangoPlayable'] != item['mangoPlayable']) {
      return;
    }
    final checked = _mangoQueue;
    await command('PLAY_QUEUE_ITEM', {
      'item': item['id'],
      'revision': revision,
      if (checked) 'mode': 'mangoMediaId',
    }, checked ? 'canPlayMangoQueue' : 'canPlayQueueItem');
  }

  Future<bool> readQueue([int offset = 0]) => _readQueue(offset);
  Future<bool> _readQueue(
    int offset, {
    bool extending = false,
    bool updating = false,
    Object? search,
  }) async {
    if (!can('canReadQueue') ||
        busy ||
        _nativeQueueLoading ||
        _dispatchingQueue ||
        (!extending && _queueRead != null) ||
        offset < 0 ||
        (offset != 0 &&
            (queueChanged ||
                offset != queueNextOffset ||
                queueRevision.isEmpty))) {
      return false;
    }
    _cancelQueueUpdate();
    if (offset == 0) _requestedAppleRevision = _appleRevision;
    if (!extending && _foreground && _tab == 2) _queueIntent = true;
    _dispatchingQueue = true;
    final target = _queueGesture;
    notifyListeners();
    try {
      // A synchronous listener can navigate away or change players.
      if (_disposed ||
          !identical(target, _queueGesture) ||
          (search != null &&
              (!identical(search, _queueScan) ||
                  !_foreground ||
                  _tab != 2 ||
                  busy)) ||
          (updating &&
              (!_foreground ||
                  _tab != 2 ||
                  !_queueIntent ||
                  libraryLoading ||
                  !queueChanged ||
                  _appleRevision != _requestedAppleRevision))) {
        return false;
      }
      return await command('GET_QUEUE', {
        'offset': offset,
        if (offset != 0) 'revision': queueRevision,
      }, 'canReadQueue');
    } finally {
      _dispatchingQueue = false;
      if (!_disposed) _checkQueueChange();
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _endCoverRead();
    _browsingVolume = null;
    _interruptedFolder = null;
    _finishVolumeReceipt();
    _forgetAppleStart();
    dismissLyrics(notify: false);
    cancelLibrarySwitch();
    _clearList();
    _clearQueueSearch();
    _finishQueueRead();
    _cancelQueueUpdate();
    _disposed = true;
    _selection = null;
    _subscription?.cancel();
    _readingExpiry?.cancel();
    mangoTimer.dispose();
    super.dispose();
  }
}
