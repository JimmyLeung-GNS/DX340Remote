import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'apple_library.dart';
import 'elapsed_time.dart';
import 'lyric_lookup.dart';
import 'lyric_reader.dart';
import 'lyric_sources.dart';
import 'lyric_store.dart';
import 'lyric_versions.dart';
import 'lyrics.dart';
import 'playback_shortcut.dart';
import 'player_volume.dart';
import 'remote.dart';

// Capture at the request, not at the first frame of the route. Another
// snapshot can arrive while Flutter is opening or replacing the page.
typedef _ReaderStart = ({
  Object? scope,
  Object? returnPage,
  String? recording,
  String clock,
  String file,
});

_ReaderStart _readerStart(Remote remote) => (
  scope: remote.lyricReaderScope,
  returnPage: remote.lyricReturnPage,
  recording: remote.lyricStorageKey,
  clock: remote.lyricClockKey,
  file: remote.musicLyricsKey,
);

/// No restorable route or text in native snapshots. Opening the reader only
/// checks offline sources. The player panel requires a second deliberate tap.
Future<void> showTrackLyrics(
  BuildContext context,
  Remote remote,
  String key,
  bool ios, {
  LyricLookup? lookup,
}) async {
  if (!remote.canOpenLyrics || remote.lyricViewKey != key) return;
  var start = _readerStart(remote);
  unawaited(remote.requestLyrics(key));
  var session = remote.lyricSession;
  if (session == null) return;
  var track = key;
  try {
    await Navigator.push<void>(
      context,
      PageRouteBuilder<void>(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 330),
        reverseTransitionDuration: const Duration(milliseconds: 230),
        pageBuilder: (context, _, _) => StatefulBuilder(
          builder: (context, replace) => _LyricsPage(
            key: ObjectKey(session),
            remote: remote,
            start: start,
            track: track,
            session: session!,
            ios: ios,
            lookup: lookup ?? remote.lyricLookup,
            reopen: (expected, {panelOnly = false, following = false}) {
              // A fresh reader never inherits text or search results. Only a
              // separate tap on the Apple button can request the player panel.
              if (!context.mounted ||
                  ModalRoute.of(context)?.isCurrent != true ||
                  expected != remote.lyricViewKey ||
                  (following && (panelOnly || remote.lyricSession != null)) ||
                  (panelOnly && expected != remote.panelLyricsKey) ||
                  remote.busy ||
                  remote.libraryLoading ||
                  remote.fetchingLyrics) {
                return;
              }
              if (session == remote.lyricSession && expected == track) {
                remote.dismissLyrics(notify: false);
              }
              if (!remote.canOpenLyrics) return;
              final requested = _readerStart(remote);
              unawaited(
                remote.requestLyrics(
                  expected,
                  panelOnly: panelOnly,
                  following: following,
                ),
              );
              final next = remote.lyricSession;
              if (next == null) return;
              replace(() {
                start = requested;
                session = next;
                track = expected;
              });
            },
          ),
        ),
        transitionsBuilder: (context, animation, _, child) =>
            MediaQuery.disableAnimationsOf(context)
            ? child
            : SlideTransition(
                position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                    .animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                child: child,
              ),
      ),
    );
  } finally {
    if (remote.lyricSession == session) remote.dismissLyrics();
  }
}

class _LyricsPage extends StatefulWidget {
  const _LyricsPage({
    super.key,
    required this.remote,
    required this.start,
    required this.reopen,
    required this.track,
    required this.session,
    required this.ios,
    required this.lookup,
  });
  final Remote remote;
  final _ReaderStart start;
  final String track;
  final void Function(String key, {bool panelOnly, bool following}) reopen;
  final Object session;
  final bool ios;
  final LyricLookup lookup;
  @override
  State<_LyricsPage> createState() => _LyricsPageState();
}

enum _Panel { reader, search, paste, options, publish, music }

class _LyricsPageState extends State<_LyricsPage> {
  Remote get r => widget.remote;
  bool get current =>
      widget.session == r.lyricSession && r.lyricViewKey == widget.track;
  _Panel _panel = _Panel.reader;
  LyricVersions? _versions;
  String get _searchAction =>
      _versions == null ? 'Find online' : 'Other versions';
  SavedLyrics? _chosen;
  SavedLyrics? _musicChoice;
  SavedLyrics? _saved;
  LyricDocument? _apple;
  LyricDocument? _translated;
  LyricDocument? get doc => _translated ?? _chosen?.document ?? _apple;
  Json? _received;
  bool _translation = true;
  bool _volumeOpen = false;
  bool _busy = false;
  bool _sendingWatch = false;
  bool _savingCopy = false;
  bool _hadFreshReading = false;
  bool get _freshReading => r.mangoTimer.value?.stale == false;
  Object? _readerScope;
  late String _readerClock;
  Object? _nextSong;
  Timer? _settle, _expiry;
  Timer? _linkReturn;
  String _lastSample = '';
  String? _hiddenSample;
  late final Object _openingGrant;
  bool _routeCurrent = false;
  bool _waitingForMetadata = false;
  bool _offlineCheckPending = false;
  bool _followingOffline = false;
  Object? _translationRequest;
  void _cancelTranslation() {
    if (_translationRequest == null) return;
    _translationRequest = null;
    _busy = false;
    unawaited(
      r.bridge.call('cancelTranslation').then<void>((_) {}, onError: (_) {}),
    );
  }

  int _offset = 0;
  double _size = 28;
  String _notice = '';
  String _watchNotice = '';
  bool get live =>
      r.liveLyricKey.isNotEmpty && r.liveLyricKey == r.state['lyricsClockKey'];
  bool get stored =>
      _saved != null &&
      identical(_chosen, _saved) &&
      _saved?.offsetMs == _offset;
  bool get own => _chosen != null;
  bool get canStore => r.savedLyrics != null && r.lyricStorageKey != null;
  bool get _rememberMusic =>
      widget.ios &&
      canStore &&
      _saved == null &&
      r.lyricSong.album.trim().isNotEmpty;
  @override
  void initState() {
    super.initState();
    _openingGrant = r.connectionGesture;
    _readerScope = widget.start.scope;
    _readerClock = widget.start.clock;
    r.addListener(_changed);
    _hadFreshReading = _freshReading;
    r.mangoTimer.addListener(_clockChanged);
    _receive();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) == true;
    if (_routeCurrent == visible) return;
    _routeCurrent = visible;
    // A dialog can outlast the settle timer. While covered, still clear old
    // words and invalidate grants, but don't read. Returning may be the only
    // event we get for a paused song, so recheck the latest target here.
    if (!visible) {
      _settle?.cancel();
      _nextSong = null;
    } else if (!current) {
      _followSongChange();
    }
  }

  void _stopFollowing() {
    _hiddenSample = null;
    _linkReturn?.cancel();
    _linkReturn = null;
    _settle?.cancel();
    _expiry?.cancel();
    _settle = _expiry = null;
    _readerScope = _nextSong = null;
    _waitingForMetadata = false;
  }

  void _waitForReturn() {
    _linkReturn ??= Timer(const Duration(seconds: 30), () {
      if (mounted) setState(_stopFollowing);
    });
  }

  // A local read can still be in flight or waiting for the new song's
  // metadata when the app leaves. Never retain a panel, preview or action.
  bool get _offlineReader =>
      _panel == _Panel.reader &&
      !_busy &&
      _translated == null &&
      (_offlineCheckPending ||
          _received?['interruptedOffline'] == true ||
          stored ||
          (_chosen != null && identical(_received?['local'], _chosen)) ||
          (_chosen == null &&
              _received?['fromPanel'] != true &&
              const {
                'LYRICS_UNAVAILABLE',
                'PHONE_ONLY',
              }.contains(_received?['code'])));

  // Discard the old request and document on either interruption. After Home
  // require an uninterrupted grant as well as a new foreground state sample.
  // A separate native retry can replace the grant only while we stay visible.
  bool _checkLink() {
    final page = widget.start.returnPage;
    if (r.lyricReaderHidden || _hiddenSample != null) {
      if (page == null ||
          page != r.lyricReturnPage ||
          _openingGrant != r.connectionGesture ||
          _lastSample.trim().isEmpty) {
        _stopFollowing();
        return false;
      }
      if (r.lyricReaderHidden) {
        final local = _waitingForMetadata ? _followingOffline : _offlineReader;
        if (_linkReturn != null || (_hiddenSample == null && !local)) {
          _stopFollowing();
        } else {
          _settle?.cancel();
          _nextSong = null;
          _hiddenSample = r.lyricStateSample;
        }
        return false;
      }
      _waitForReturn();
    } else if (r.retryingLyricLink &&
        page != null &&
        _lastSample.trim().isNotEmpty) {
      _settle?.cancel();
      _nextSong = null;
      _waitForReturn();
      return false;
    }
    if (_linkReturn != null) {
      if (page == null || page != r.lyricReturnPage) {
        _stopFollowing();
        return false;
      }
      final sample = r.lyricStateSample;
      if (sample.trim().isEmpty ||
          sample == _lastSample ||
          sample == _hiddenSample) {
        _settle?.cancel();
        _nextSong = null;
        return false;
      }
      _readerScope = r.lyricReaderScope;
    }
    if (_readerScope != r.lyricReaderScope) {
      _stopFollowing();
      return false;
    }
    return true;
  }

  // Mango may send a new queue number before its new title. Wait for a
  // stable recording instead of reopening the old song with the new number.
  Object? get _target {
    if (!r.canOpenLyrics) return null;
    final previous = widget.start;
    final next = _readerStart(r);
    if (next.recording == null) return null;
    // A usable playback position can arrive after the recording-scoped
    // file. This authorizes only an offline read, never a screen or timer.
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(next.clock) &&
        (r.state['lyricsClockKey'] != null || next.file.isEmpty)) {
      return null;
    }
    if (next.recording == previous.recording) {
      // Buffering can temporarily remove both handles. A local match may
      // also arrive after the clock. Only fill gaps, never substitute a
      // different clock or file under the same recording metadata.
      if ((_readerClock.isNotEmpty && next.clock != _readerClock) ||
          (previous.file.isNotEmpty && next.file != previous.file)) {
        return null;
      }
    } else if ((_readerClock.isNotEmpty && next.clock == _readerClock) ||
        (previous.file.isNotEmpty && next.file == previous.file)) {
      return null;
    }
    return (r.lyricViewKey, next);
  }

  void _followSongChange() {
    if (_readerScope == null) return;
    // A Watch message is a one-shot offer of the old recording. Its
    // acknowledgement cannot keep the phone waiting or send the next song.
    final watchOffer = _panel == _Panel.options && _watchNotice.isNotEmpty;
    // A local results list belongs to the old song, just like its words.
    // Drop it and resume the reader. Never reopen the list, choose a version
    // or repeat a save on behalf of the new recording.
    final localReader = _panel == _Panel.reader || _panel == _Panel.music;
    if (r.lyricSession != null ||
        (!localReader && !watchOffer) ||
        (_busy && !_sendingWatch && !_savingCopy) ||
        _volumeOpen) {
      _stopFollowing();
      return;
    }
    if (!_checkLink()) return;
    // An incomplete recording may last a whole song. Retire the spinner,
    // but keep observing normal state events in this open, foreground reader.
    // Nothing is polled or fetched until the recording is confirmed.
    if (!_waitingForMetadata) {
      _followingOffline = _offlineReader;
      _waitingForMetadata = true;
      _expiry = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _expiry = null);
      });
    }
    final next = _routeCurrent ? _target : null;
    if (_nextSong == next) return;
    _settle?.cancel();
    _nextSong = next;
    if (next == null) return;
    _settle = Timer(const Duration(milliseconds: 700), () {
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          _readerScope != r.lyricReaderScope ||
          next != _target) {
        return;
      }
      widget.reopen(r.lyricViewKey, following: true);
    });
  }

  void _receive() {
    final reply = r.lyrics;
    if (!current) _followSongChange();
    if (!current || r.deviceVolume == null) _volumeOpen = false;
    if (!current) {
      widget.lookup.cancel();
      _cancelTranslation();
      if (_sendingWatch || _savingCopy) {
        _busy = _sendingWatch = _savingCopy = false;
      }
      _panel = _Panel.reader;
      _received = null;
      _versions = null;
      _saved = _chosen = _musicChoice = null;
      _translated = _apple = null;
      _watchNotice = '';
      _notice = '';
      return;
    }
    _lastSample = r.lyricStateSample;
    _offlineCheckPending = r.checkingOfflineLyrics;
    if (_readerClock.isEmpty) _readerClock = r.lyricClockKey;
    if (identical(_received, reply)) return;
    _received = reply;
    if (reply?['saved'] case final SavedLyrics saved) {
      _saved = saved;
      if (_chosen == null) {
        _chosen = saved;
        _offset = saved.offsetMs;
      }
    }
    if (reply?['local'] case final SavedLyrics local) {
      _chosen ??= local;
    }
    final text = textValue(reply?['text']);
    if (text.isNotEmpty) _apple = LyricDocument.parse(text, allowTiming: false);
  }

  void _changed() {
    if (mounted) setState(_receive);
  }

  // Update the caption and badge on loss or recovery only. Ordinary seconds
  // belong to ElapsedTime and must leave a manually scrolled reader alone.
  void _clockChanged() {
    if (mounted && _hadFreshReading != _freshReading) {
      setState(() => _hadFreshReading = _freshReading);
    }
  }

  @override
  void dispose() {
    _stopFollowing();
    widget.lookup.cancel();
    _cancelTranslation();
    r.mangoTimer.removeListener(_clockChanged);
    r.removeListener(_changed);
    super.dispose();
  }

  void _open(_Panel panel) {
    if (!current) return;
    if (panel != _Panel.options) _cancelTranslation();
    if (_busy && panel != _Panel.reader && panel != _Panel.paste) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _panel = panel;
      _volumeOpen = false;
      _watchNotice = '';
      _notice = '';
    });
  }

  void _select(SavedLyrics value) {
    if (!current) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _panel = _Panel.reader;
      _notice = '';
      _watchNotice = '';
      _chosen = value;
      _translated = null;
      _translation = true;
      _offset = value.offsetMs;
    });
  }

  Future<void> _pickFile() async {
    if (_busy || !current || live || r.fetchingLyrics) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _notice = '';
    });
    try {
      SavedLyrics? file;
      var rejected = false;
      try {
        file = await r.pickLyricsFile(widget.session);
      } on FormatException {
        rejected = true;
      }
      if (!mounted || !current) return;
      // Files may have backgrounded Remote and cleared the in-memory view.
      // Re-check even after rejection so a paste cannot silently replace it.
      if (_saved == null && canStore) {
        final existing = await r.readSavedLyrics(widget.session);
        if (!mounted || !current) return;
        _saved = existing;
      }
      if (file != null) {
        _select(file);
        return;
      }
      if (_panel == _Panel.reader && _saved != null) {
        _select(_saved!);
        if (!rejected) return;
      }
      _open(_Panel.paste);
      if (rejected) {
        setState(() {
          _notice =
              'Choose a UTF-8 .lrc or .txt file up to 64 KB and 600 lines.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool remove = false, bool firstChoice = false}) async {
    if (_busy || !current || !canStore || _chosen == null) return;
    if (firstChoice && (!_rememberMusic || !identical(_chosen, _musicChoice))) {
      return;
    }
    final file = r.lyricStorageKey!;
    final choice = _chosen!;
    final data = choice.offsetMs == _offset
        ? choice
        : SavedLyrics(choice.document, choice.source, offsetMs: _offset);
    setState(() => _busy = _savingCopy = true);
    if (firstChoice) {
      // Opening the player panel can skip the normal offline lookup. Protect
      // existing copies even when Apple reports a rounded duration this time.
      final previous = await r.readSavedLyrics(widget.session);
      if (!mounted || !current) return;
      if (previous != null || file != r.lyricStorageKey || _chosen != choice) {
        setState(() {
          _busy = _savingCopy = false;
          if (previous != null) {
            _saved = previous;
            _notice = 'Your offline copy is unchanged.';
          }
        });
        return;
      }
    }
    final success = remove
        ? await r.savedLyrics!.remove(file)
        : firstChoice
        ? await r.savedLyrics!.saveIfAbsent(file, data)
        : await r.savedLyrics!.save(file, data);
    if (!mounted || !current) return;
    setState(() {
      _busy = _savingCopy = false;
      if (success) {
        _saved = remove ? null : data;
        if (!remove) _chosen = data;
      }
      _notice = !success
          ? 'Couldn’t update saved lyrics. Check space or remove a saved song.'
          : remove
          ? 'Offline copy removed. Close to discard this view.'
          : 'Saved on this phone for offline use.';
    });
  }

  Future<void> _translate(String language) async {
    if (_busy || !current || _chosen == null) return;
    final source = _chosen!.document;
    final request = _translationRequest = Object();
    setState(() {
      _busy = true;
      _notice = 'Translating on iPhone…';
    });
    try {
      final result = await r.bridge
          .call('translateLyrics', {
            'target': language,
            'lines': source.lines.map((l) => l.text).toList(),
          })
          .timeout(const Duration(seconds: 45));
      if (!mounted ||
          !current ||
          _translationRequest != request ||
          source != _chosen?.document) {
        return;
      }
      final translated = result is List ? source.translated(result) : null;
      if (translated == null) throw const FormatException();
      setState(() {
        _translated = translated;
        _translation = true;
        _panel = _Panel.reader;
        _notice = '';
      });
    } catch (_) {
      if (_translationRequest != request) return;
      _cancelTranslation();
      if (mounted && current) {
        setState(
          () => _notice =
              'On iOS 26 or later, download both languages in Apple Translate first. Some language pairs are unavailable.',
        );
      }
    } finally {
      if (mounted && current && _translationRequest == request) {
        setState(() {
          _translationRequest = null;
          _busy = false;
        });
      }
    }
  }

  Future<void> _sendWatch() async {
    final words = doc;
    if (_busy ||
        !current ||
        !widget.ios ||
        !r.canShareLyrics ||
        !own ||
        words == null) {
      return;
    }
    setState(() {
      _busy = _sendingWatch = true;
      _watchNotice = 'Sending to your Watch…';
    });
    try {
      final result = await r.bridge
          .call('sendWatchLyrics', {
            'key': r.state['lyricsClockKey'],
            'offset': _offset,
            'lines': [
              for (final line in words.lines)
                {
                  if (line.atMs != null) 'ms': line.atMs,
                  'text': _translation && line.translation.isNotEmpty
                      ? '${line.text}\n${line.translation}'
                      : line.text,
                },
            ],
          })
          .timeout(const Duration(seconds: 12));
      if (!mounted || !current || _panel != _Panel.options) return;
      setState(() {
        _watchNotice = switch (result) {
          'shown' => 'Lyrics opened on your Watch.',
          'large' => 'This version is too large to send.',
          'busy' => 'Wait for the last send to finish.',
          'activating' => 'Watch connection starting. Try again in a moment.',
          'notPaired' => 'This iPhone has no paired Watch.',
          'notInstalled' =>
            'Check that DX340 Remote is installed on your paired Watch.',
          'unreachable' =>
            'Keep Lyrics open on your awake Watch and try again.',
          'changed' =>
            'Open Lyrics for the same song on your Watch and try again.',
          'timeout' => 'No reply. Check Lyrics on your Watch.',
          _ => 'Reconnect to the player and try again.',
        };
      });
    } catch (_) {
      if (mounted && current && _panel == _Panel.options) {
        setState(() => _watchNotice = 'No reply. Check Lyrics on your Watch.');
      }
    } finally {
      if (mounted && current) setState(() => _busy = _sendingWatch = false);
    }
  }

  Future<void> _share() async {
    if (_busy ||
        !current ||
        !widget.ios ||
        !r.canShareLyrics ||
        !own ||
        doc?.timed != true ||
        live) {
      return;
    }
    final data = doc!;
    setState(() => _busy = true);
    try {
      final result = await r.bridge.call('startLiveLyrics', {
        'key': r.state['lyricsClockKey'],
        'offset': _offset,
        'lines': [
          for (final line in data.lines)
            {
              'ms': line.atMs,
              'text': line.text,
              if (_translation) 'translation': line.translation,
            },
        ],
      });
      if (!mounted || !current) return;
      setState(() {
        if (result == true) _panel = _Panel.reader;
        _notice = result == true
            ? 'Live lyrics enabled for this song.'
            : 'Couldn’t start Live Lyrics. Refresh Player and check Live Activities for Remote in iPhone Settings.';
      });
    } catch (_) {
      if (mounted && current) {
        setState(
          () => _notice =
              'Live lyrics need a connected player and Live Activities enabled on iPhone.',
        );
      }
    } finally {
      if (mounted && current) setState(() => _busy = false);
    }
  }

  bool get _canRefresh =>
      current &&
      !own &&
      !live &&
      !r.fetchingLyrics &&
      r.lyricsKey == widget.track &&
      !_busy &&
      !r.busy &&
      !r.libraryLoading;

  bool get _canAskPanel =>
      r.panelLyricsKey == widget.track &&
      !live &&
      !r.fetchingLyrics &&
      _apple == null &&
      _saved == null;

  Widget _panelAction() => _row(
    CupertinoIcons.music_note,
    'Read Apple Music lyrics',
    r.busy || r.libraryLoading
        ? null
        : () => widget.reopen(widget.track, panelOnly: true),
    hint: 'Shows visible lines only. This can wake the player.',
  );

  void _refresh() {
    if (_canRefresh) widget.reopen(widget.track, panelOnly: _apple != null);
  }

  String get _emptyTitle => switch (textValue(_received?['code'])) {
    'INVALID_LYRICS' => 'Couldn’t read lyrics',
    'SOURCE_TIMEOUT' => 'Lyrics check timed out',
    'UI_BUSY' || 'SOURCE_BUSY' => 'Player busy',
    'STALE_LIBRARY' || 'MUSIC_FOLDER_UNAVAILABLE' => 'Can’t read Music',
    'EXPIRED_ITEM' => 'Song changed',
    _ when _canAskPanel && _received?['fromPanel'] != true =>
      'No offline lyrics yet',
    'PHONE_ONLY' => 'Lyrics for this song',
    _ => 'No lyrics from the player',
  };

  String get _status => switch (textValue(_received?['code'])) {
    'INVALID_LYRICS' =>
      'The file didn’t arrive intact. Try again to read it from Music.',
    'PHONE_ONLY' when r.panelLyricsKey.isNotEmpty =>
      'Add a full LRC or text file and save it on this phone. Reading it offline keeps the player asleep.',
    'PHONE_ONLY' when r.musicLyrics =>
      'Play a song from Music with a matching .lrc file beside it, or add a copy from this phone.',
    'PHONE_ONLY' =>
      'Add a lyrics file or paste text. Saved songs open here offline. Online search is optional.',
    'UI_BUSY' ||
    'SOURCE_BUSY' => 'Finish the current library action, then try again.',
    'STALE_LIBRARY' || 'MUSIC_FOLDER_UNAVAILABLE' =>
      'Music changed or couldn’t be read. Check folder access in Companion, or add a file from this phone.',
    'UI_SCREEN_UNLOCK_REQUIRED' =>
      'Unlock the player to read Apple Music lyrics.',
    'EXPIRED_ITEM' =>
      'The track changed. Open Lyrics again for the current song.',
    'SOURCE_TIMEOUT'
        when _received?['fromPanel'] != true && r.musicLyricsKey.isNotEmpty =>
      'Try again to check Music without waking the player.',
    'SOURCE_TIMEOUT' => 'The player didn’t finish in time. Try Lyrics again.',
    'UI_FOREGROUND_REQUIRED' || 'UI_ACTION_INTERRUPTED' =>
      'Apple Music couldn’t open its lyrics panel. Check the player for a prompt.',
    'LYRICS_UNAVAILABLE'
        when _received?['fromPanel'] != true && r.canChooseMusicLyrics =>
      'No exact match in Music. Use Find in Music to check other recordings or add a timed .lrc file.',
    'LYRICS_UNAVAILABLE' when _received?['fromPanel'] != true =>
      'No readable .lrc file matched this song in Music. Add a full LRC or text file and save it for offline use.',
    'LYRICS_UNAVAILABLE' when r.canChooseMusicLyrics =>
      'Apple Music didn’t show lyrics. Use Find in Music to choose a recording, or add a file from this phone.',
    _ when r.musicLyrics || r.panelLyricsKey.isEmpty =>
      'No readable .lrc file matched this song in Music. Check that the filenames match, or add a copy from this phone.',
    _ =>
      'Apple Music didn’t show lyrics for this track. Try again or add your own lyrics to use offline.',
  };

  Widget _button(IconData icon, String label, VoidCallback? onPressed) =>
      IconButton(
        tooltip: label,
        onPressed: onPressed,
        constraints: const BoxConstraints(minHeight: 46, minWidth: 46),
        padding: EdgeInsets.zero,
        color: Colors.white,
        icon: Icon(icon, size: 24),
      );

  Widget _musicVersionsButton() => _row(
    CupertinoIcons.folder,
    'Find in Music',
    live || r.busy || r.libraryLoading || r.fetchingLyrics
        ? null
        : () => _open(_Panel.music),
    hint: 'Match by album or concert. Works offline.',
  );

  Widget _row(
    IconData icon,
    String name,
    VoidCallback? tap, {
    String? hint,
    bool announce = false,
  }) => ListTile(
    textColor: Colors.white,
    iconColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
    minLeadingWidth: 24,
    leading: Icon(icon, size: 22),
    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: hint == null
        ? null
        : Semantics(
            liveRegion: announce,
            child: Text(hint, style: const TextStyle(color: Colors.white70)),
          ),
    trailing: const Icon(
      CupertinoIcons.chevron_forward,
      color: Colors.white54,
      size: 17,
    ),
    enabled: tap != null && !_busy,
    onTap: _busy ? null : tap,
  );

  Widget _readerAction(
    IconData icon,
    String name,
    String caption,
    VoidCallback? press,
  ) {
    final roomy =
        MediaQuery.sizeOf(context).width >= 320 &&
        MediaQuery.textScalerOf(context).scale(13) <= 16;
    if (!roomy) return _button(icon, name, press);
    return Expanded(
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: Semantics(
          label: name,
          button: true,
          enabled: press != null,
          onTap: press,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: press,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: press == null ? Colors.white38 : Colors.white,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _expired() {
    if (_linkReturn != null && !r.authorized) {
      return const Center(child: Text('Reconnecting to player…'));
    }
    if (_linkReturn != null || _expiry != null || _settle?.isActive == true) {
      return const Center(child: Text('Checking current song…'));
    }
    if (_waitingForMetadata) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Waiting for song details',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Once the player confirms the song, we’ll check for offline lyrics automatically.',
            style: TextStyle(fontSize: 17, height: 1.35),
          ),
          if (live)
            _row(
              CupertinoIcons.lock_open,
              'Stop Live Lyrics',
              r.stopLiveLyrics,
            ),
        ],
      );
    }
    final next = r.lyricViewKey;
    final same = next.isNotEmpty && next == widget.track;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          same
              ? 'Lyrics were cleared. Check the song before reopening.'
              : 'Track or connection changed. Open Lyrics again for the current song.',
          style: const TextStyle(fontSize: 18, height: 1.35),
        ),
        if (r.canOpenLyrics) ...[
          const SizedBox(height: 16),
          Text(
            r.lyricSong.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          if (r.lyricSong.artist.isNotEmpty) Text(r.lyricSong.artist),
          const SizedBox(height: 16),
          FilledButton(
            key: ValueKey(next),
            onPressed: () => widget.reopen(next),
            child: Text(same ? 'Open lyrics again' : 'Open current lyrics'),
          ),
        ],
        if (live)
          _row(CupertinoIcons.lock_open, 'Stop Live Lyrics', r.stopLiveLyrics),
      ],
    );
  }

  Widget _options() {
    final timed = doc?.timed == true;
    return ListView(
      // The Lock Screen explanation must start at the top even when its
      // entry in Lyrics options was reached by scrolling.
      key: ValueKey(_panel),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      children: [
        if (_panel == _Panel.publish) ...[
          const Text(
            'Live lyrics',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          const Text(
            'Anyone who can see your Lock Screen or Dynamic Island may see the song and lyrics. The activity continues after you close this screen. Stop it in Player or dismiss it on your iPhone.',
          ),
          const SizedBox(height: 16),
          const Text(
            'While this song plays, Companion sends timing updates over Bluetooth. iOS can delay updates. The view will show when it needs to refresh.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _share,
            child: const Text('Show on Lock Screen'),
          ),
        ] else ...[
          const Text(
            'Lyrics options',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          if (widget.ios && own)
            _row(
              Icons.watch_outlined,
              'Send to Apple Watch',
              r.canShareLyrics ? _sendWatch : null,
              announce: _watchNotice.isNotEmpty,
              hint: _watchNotice.isNotEmpty
                  ? _watchNotice
                  : r.canShareLyrics
                  ? 'Open Lyrics on your Watch for this song first.'
                  : 'Refresh Player to get the song timing.',
            ),
          if (r.canChooseMusicLyrics && !live) _musicVersionsButton(),
          if (own && canStore)
            _row(
              stored ? CupertinoIcons.trash : CupertinoIcons.square_arrow_down,
              stored
                  ? 'Remove offline copy'
                  : _saved != null
                  ? 'Replace offline copy'
                  : 'Save offline',
              () => _save(remove: stored),
              hint: 'Only this recording on this phone.',
            ),
          if (own && !canStore)
            const Text(
              'Saving needs a title, artist, duration and recognized player.',
            ),
          if (widget.ios && live)
            _row(CupertinoIcons.lock_open, 'Stop Live Lyrics', r.stopLiveLyrics)
          else if (widget.ios && timed && own)
            _row(
              CupertinoIcons.lock_fill,
              'Lock Screen & Dynamic Island',
              r.canShareLyrics ? () => _open(_Panel.publish) : null,
              hint: r.canShareLyrics
                  ? 'For this song only.'
                  : 'Update Companion and refresh Player first.',
            ),
          if (doc?.bilingual == true)
            _row(
              CupertinoIcons.text_bubble,
              _translation ? 'Hide second line' : 'Show both languages',
              live ? null : () => setState(() => _translation = !_translation),
            ),
          if (widget.ios && own && _chosen!.document.bilingual == false) ...[
            _row(
              CupertinoIcons.globe,
              'Translate to 繁體中文',
              live ? null : () => _translate('zh-Hant'),
              hint:
                  'Uses languages installed on iPhone. Translations stay in this view.',
            ),
            _row(
              CupertinoIcons.globe,
              'Translate to English',
              live ? null : () => _translate('en'),
            ),
          ],
          if (doc != null) ...[
            Row(
              children: [
                _button(
                  CupertinoIcons.minus_circle,
                  'Smaller text',
                  _size > 20 ? () => setState(() => _size -= 4) : null,
                ),
                const Expanded(
                  child: Text('Text size', textAlign: TextAlign.center),
                ),
                _button(
                  CupertinoIcons.plus_circle,
                  'Larger text',
                  _size < 40 ? () => setState(() => _size += 4) : null,
                ),
              ],
            ),
            if (timed) ...[
              Row(
                children: [
                  _button(
                    CupertinoIcons.gobackward,
                    'Show later',
                    !_busy && !live && _offset > -15000
                        ? () => setState(() => _offset -= 250)
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      _offset == 0
                          ? 'Timing · 0 s'
                          : '${(_offset.abs() / 1000).toStringAsFixed(2)} s ${_offset > 0 ? 'earlier' : 'later'}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  _button(
                    CupertinoIcons.goforward,
                    'Show earlier',
                    !_busy && !live && _offset < 15000
                        ? () => setState(() => _offset += 250)
                        : null,
                  ),
                ],
              ),
              if (live)
                const Text(
                  'Stop Live Lyrics before changing timing, version or language.',
                ),
              if (r.canSeekLyrics)
                const Padding(
                  padding: EdgeInsets.only(top: 4, bottom: 8),
                  child: Text(
                    'Tap a timed line, then confirm to jump to it. Scrolling alone keeps the song where it is.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
            ],
          ],
          const Divider(color: Colors.white24),
          if (_canRefresh && (_apple != null || r.musicLyricsKey.isNotEmpty))
            _row(
              CupertinoIcons.refresh,
              doc == null ? 'Try again' : 'Refresh player lyrics',
              _canRefresh ? _refresh : null,
            ),
          _row(
            CupertinoIcons.doc_text,
            'Add lyrics',
            live ? null : () => _open(_Panel.paste),
            hint: 'Use plain text or timed LRC.',
          ),
          _row(
            CupertinoIcons.search,
            _searchAction,
            live ? null : () => _open(_Panel.search),
            hint: _versions == null
                ? 'Check other recordings on LRCLIB.'
                : 'Reopen your last results for this song.',
          ),
          if (_canAskPanel) _panelAction(),
          if (_received?['local'] case final SavedLyrics local)
            if (!identical(_chosen, local) && _saved == null)
              _row(
                CupertinoIcons.folder,
                'Open Music folder lyrics',
                live ? null : () => _select(local),
              ),
          if (_apple != null && own)
            _row(
              CupertinoIcons.music_note,
              'Show player lyrics',
              live
                  ? null
                  : () => setState(() {
                      _chosen = null;
                      _translated = null;
                      _offset = 0;
                      _panel = _Panel.reader;
                    }),
            ),
          if (_saved != null && !identical(_chosen, _saved))
            _row(
              CupertinoIcons.square_arrow_down,
              'Open saved lyrics',
              live ? null : () => _select(_saved!),
            ),
        ],
        if (_notice.isNotEmpty)
          Semantics(liveRegion: true, child: Text(_notice)),
      ],
    );
  }

  Widget _reader(bool short) {
    final words = doc;
    if (words == null) {
      return ListView(
        padding: EdgeInsets.fromLTRB(22, short ? 8 : 36, 22, 24),
        children: [
          if (!short) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: Icon(
                CupertinoIcons.quote_bubble,
                color: Colors.white70,
                size: 38,
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (r.fetchingLyrics) ...[
            const LinearProgressIndicator(
              color: Colors.white,
              backgroundColor: Colors.white12,
            ),
            const SizedBox(height: 16),
            Text(
              r.readingPlayerLyrics
                  ? r.readingMusicFile
                        ? 'Reading .lrc from Music'
                        : 'Reading lyrics from Apple Music'
                  : 'Checking saved lyrics…',
            ),
          ] else ...[
            Text(
              _emptyTitle,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                letterSpacing: -.6,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _status,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 17,
                height: 1.36,
              ),
            ),
          ],
          const SizedBox(height: 22),
          if (widget.ios && live)
            _row(
              CupertinoIcons.lock_open,
              'Stop Live Lyrics',
              r.stopLiveLyrics,
            ),
          if (r.canChooseMusicLyrics && !live && !r.fetchingLyrics)
            _musicVersionsButton(),
          _row(
            CupertinoIcons.doc_text,
            'Add lyrics',
            live ? null : () => _open(_Panel.paste),
            hint: 'A timed LRC follows the song. Plain text scrolls by hand.',
          ),
          if (_canAskPanel) _panelAction(),
          if (_canRefresh && r.musicLyricsKey.isNotEmpty)
            _row(
              CupertinoIcons.refresh,
              'Try again',
              _refresh,
              hint: 'Check Music again without waking the player.',
            ),
          _row(
            CupertinoIcons.search,
            _searchAction,
            live ? null : () => _open(_Panel.search),
          ),
        ],
      );
    }
    final caption = own
        ? [
            identical(_received?['local'], _chosen) ||
                    identical(_musicChoice, _chosen)
                ? 'Music folder'
                : _chosen!.source == 'import'
                ? 'Your lyrics'
                : 'LRCLIB',
            if (stored) 'Offline',
            _timingLabel(words),
          ].join(' · ')
        : _received?['excerpt'] == true
        ? 'Visible lines on the player'
        : 'Apple Music · Plain text';
    return LyricReader(
      remote: r,
      allowSeek: own && !_busy && !_volumeOpen,
      document: words,
      offset: _offset,
      translation: _translation,
      size: _size,
      caption: caption,
      credits: own ? '' : textValue(_received?['credits']),
      ios: widget.ios,
    );
  }

  String _timingLabel(LyricDocument words) {
    if (!words.timed) return 'Plain text';
    if (!r.progress.hasCurrentPosition) return 'Waiting for timing';
    if (r.mirrorsMango && !_freshReading) return 'Timed';
    return r.progress.ticking ? 'Synced' : 'Timed';
  }

  @override
  Widget build(BuildContext context) {
    final active = current;
    final screen = MediaQuery.sizeOf(context);
    final large = MediaQuery.textScalerOf(context).scale(16) > 24;
    final short = screen.height - MediaQuery.viewInsetsOf(context).bottom < 340;
    final art = active ? r.artwork : null;
    final reading = _panel == _Panel.reader;
    final volume = reading && active && !short ? r.deviceVolume : null;
    final volumeGesture = r.volumeGesture;
    final adjusting = volume != null && _volumeOpen;
    final dark = ThemeData.dark(useMaterial3: true);
    final content = SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
                child: Row(
                  children: [
                    if (active && !reading)
                      _button(
                        CupertinoIcons.chevron_back,
                        'Back to lyrics',
                        () => _open(_Panel.reader),
                      )
                    else if (active &&
                        screen.width >=
                            (large ? 390 : 320) + (volume == null ? 0 : 58) &&
                        !short) ...[
                      Cover(art, size: 46),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active ? r.lyricSong.title : 'Lyrics',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              color: Colors.white,
                            ),
                          ),
                          if (active && !short && !large)
                            Text(
                              r.lyricSong.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 15,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (volume != null)
                      _button(
                        adjusting
                            ? CupertinoIcons.chevron_down_circle_fill
                            : widget.ios
                            ? CupertinoIcons.speaker_2_fill
                            : Icons.volume_up_outlined,
                        adjusting ? 'Hide volume' : 'Show volume',
                        () {
                          if (!current || r.deviceVolume == null) return;
                          setState(() => _volumeOpen = !adjusting);
                        },
                      ),
                    if (active && reading)
                      PlaybackShortcut(
                        remote: r,
                        ios: widget.ios,
                        lyricsKey: widget.track,
                      ),
                    if (active && reading)
                      _button(
                        CupertinoIcons.ellipsis_circle,
                        'Lyrics options',
                        _busy ? null : () => _open(_Panel.options),
                      ),
                    _button(
                      widget.ios
                          ? CupertinoIcons.xmark_circle_fill
                          : Icons.close,
                      'Close lyrics',
                      () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.white12),
              Expanded(
                child: !active
                    ? _expired()
                    : switch (_panel) {
                        _Panel.search || _Panel.paste => LyricSources(
                          key: ValueKey(_panel),
                          song: r.lyricSong,
                          versions: _panel == _Panel.search ? _versions : null,
                          onVersions: (results) {
                            if (current && _panel == _Panel.search) {
                              _versions = results;
                            }
                          },
                          lookup: widget.lookup,
                          importing: _panel == _Panel.paste,
                          fileError: _notice.isEmpty ? null : _notice,
                          pickFile: _busy || r.fetchingLyrics
                              ? null
                              : _pickFile,
                          current: () => current,
                          onSelect: _select,
                        ),
                        _Panel.music => LyricVersionsOnPlayer(
                          remote: r,
                          session: widget.session,
                          rememberChoice: _rememberMusic,
                          onAdd: () => _open(_Panel.paste),
                          onSelect: (lyrics) {
                            if (!current || _panel != _Panel.music) return;
                            _musicChoice = lyrics;
                            _select(lyrics);
                            if (_rememberMusic) {
                              unawaited(_save(firstChoice: true));
                            }
                          },
                        ),
                        _Panel.options || _Panel.publish => _options(),
                        _Panel.reader => _reader(short),
                      },
              ),
              if (adjusting) ...[
                const Divider(height: 1, color: Colors.white24),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: screen.height * .42),
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
                    child: PlayerVolume(
                      key: ObjectKey(volumeGesture),
                      remote: r,
                      value: volume,
                      gesture: volumeGesture,
                    ),
                  ),
                ),
              ] else ...[
                // The live Mango number is independent of the file transfer.
                // Leave off the sync badge until this recording has a document.
                if (reading &&
                    active &&
                    (doc != null || r.state['source'] == Remote.mango) &&
                    !short &&
                    !large &&
                    screen.width >= 300 &&
                    screen.height >= 500 &&
                    r.progress.hasCurrentPosition)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(23, 9, 23, 4),
                    child: Row(
                      children: [
                        if (screen.width >= 335 && doc != null) ...[
                          Text(
                            _timingLabel(doc!),
                            key: const ValueKey('lyric-timing-mode'),
                            style: const TextStyle(
                              color: Color(0xFFB4E9FF),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(child: ElapsedTime(remote: r, lyrics: true)),
                      ],
                    ),
                  ),
              ],
              if (!adjusting && reading && active && !short && doc != null) ...[
                if (_notice.isNotEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _notice,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (live)
                      _readerAction(
                        CupertinoIcons.lock_open,
                        'Stop Live Lyrics',
                        'Stop Live Lyrics',
                        r.stopLiveLyrics,
                      )
                    else ...[
                      if (!own && r.lyricsKey == widget.track)
                        _readerAction(
                          CupertinoIcons.refresh,
                          'Refresh player lyrics',
                          'Refresh',
                          _canRefresh ? _refresh : null,
                        ),
                      _readerAction(
                        CupertinoIcons.doc_text,
                        'Add lyrics',
                        'Add lyrics',
                        _busy ? null : () => _open(_Panel.paste),
                      ),
                      _readerAction(
                        CupertinoIcons.search,
                        _searchAction,
                        _versions == null ? 'Find online' : 'Versions',
                        _busy ? null : () => _open(_Panel.search),
                      ),
                      if (own && canStore)
                        _readerAction(
                          stored
                              ? CupertinoIcons.check_mark_circled_solid
                              : CupertinoIcons.square_arrow_down,
                          stored
                              ? 'Saved offline'
                              : _saved == null
                              ? 'Save offline'
                              : 'Review offline copy',
                          stored
                              ? 'Saved'
                              : _saved == null
                              ? 'Save'
                              : 'Review',
                          _busy
                              ? null
                              : stored || _saved != null
                              ? () => _open(_Panel.options)
                              : _save,
                        ),
                      if (widget.ios && own && doc!.timed && r.canShareLyrics)
                        _readerAction(
                          CupertinoIcons.lock_fill,
                          'Lock Screen & Dynamic Island',
                          'Live Lyrics',
                          _busy ? null : () => _open(_Panel.publish),
                        ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: reading && !adjusting,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && current) _open(_Panel.reader);
      },
      child: Theme(
        data: dark.copyWith(
          platform: Theme.of(context).platform,
          colorScheme: dark.colorScheme.copyWith(
            primary: const Color(0xFFB4E9FF),
          ),
        ),
        child: CupertinoTheme(
          data: const CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: Colors.white,
          ),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(
              backgroundColor: const Color(0xff142449),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF254764),
                          Color(0xFF28274E),
                          Color(0xFF121525),
                        ],
                      ),
                    ),
                  ),
                  // Let the GPU interpolate a tiny color sample. A full-screen
                  // blur on every reader animation is expensive on older phones.
                  if (art != null)
                    Image.memory(
                      art,
                      key: const ValueKey('lyric-colors'),
                      cacheWidth: 3,
                      cacheHeight: 3,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.low,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  const ColoredBox(color: Color(0x99091122)),
                  Material(type: MaterialType.transparency, child: content),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
