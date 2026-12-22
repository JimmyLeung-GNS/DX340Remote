import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'apple_library.dart';
import 'elapsed_time.dart';
import 'lyric_lookup.dart';
import 'lyric_reader.dart';
import 'lyric_sources.dart';
import 'lyric_store.dart';
import 'lyrics.dart';
import 'playback_shortcut.dart';
import 'player_volume.dart';
import 'remote.dart';

/// No restorable route or text in native snapshots. One user tap scopes both
/// the source-panel reply and all local lookups to this exact song/session.
Future<void> showTrackLyrics(
  BuildContext context,
  Remote remote,
  String key,
  bool ios, {
  LyricLookup? lookup,
}) async {
  if (!remote.canOpenLyrics || remote.lyricViewKey != key) return;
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
            track: track,
            session: session!,
            ios: ios,
            lookup: lookup ?? remote.lyricLookup,
            reopen: (expected) {
              // Changing views must never wake the player or start a search.
              // A fresh tap gets a new, separately disposable reader.
              if (!context.mounted ||
                  ModalRoute.of(context)?.isCurrent != true ||
                  !remote.canOpenLyrics ||
                  expected != remote.lyricViewKey) {
                return;
              }
              unawaited(remote.requestLyrics(expected));
              final next = remote.lyricSession;
              if (next == null) return;
              replace(() {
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
    required this.reopen,
    required this.track,
    required this.session,
    required this.ios,
    required this.lookup,
  });
  final Remote remote;
  final String track;
  final ValueChanged<String> reopen;
  final Object session;
  final bool ios;
  final LyricLookup lookup;
  @override
  State<_LyricsPage> createState() => _LyricsPageState();
}

enum _Panel { reader, search, paste, options, publish }

class _LyricsPageState extends State<_LyricsPage> {
  Remote get r => widget.remote;
  bool get current =>
      widget.session == r.lyricSession && r.lyricViewKey == widget.track;
  _Panel _panel = _Panel.reader;
  LyricVersions? _versions;
  String get _searchAction =>
      _versions == null ? 'Find online' : 'Other versions';
  SavedLyrics? _chosen;
  SavedLyrics? _saved;
  LyricDocument? _apple;
  LyricDocument? _translated;
  LyricDocument? get doc => _translated ?? _chosen?.document ?? _apple;
  Json? _received;
  bool _translation = true;
  bool _volumeOpen = false;
  bool _busy = false;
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
  bool get live =>
      r.liveLyricKey.isNotEmpty && r.liveLyricKey == r.state['lyricsClockKey'];
  bool get stored =>
      _saved != null &&
      identical(_chosen, _saved) &&
      _saved?.offsetMs == _offset;
  bool get own => _chosen != null;
  bool get canStore => r.savedLyrics != null && r.lyricStorageKey != null;
  @override
  void initState() {
    super.initState();
    r.addListener(_changed);
    _receive();
  }

  void _receive() {
    final reply = r.lyrics;
    if (!current || r.deviceVolume == null) _volumeOpen = false;
    if (!current) {
      widget.lookup.cancel();
      _cancelTranslation();
      _panel = _Panel.reader;
      _received = null;
      _versions = null;
      _saved = _chosen = null;
      _translated = _apple = null;
      _notice = '';
      return;
    }
    if (identical(_received, reply)) return;
    _received = reply;
    if (reply?['saved'] case final SavedLyrics saved) {
      _saved = saved;
      if (_chosen == null) {
        _chosen = saved;
        _offset = saved.offsetMs;
      }
    }
    final text = textValue(reply?['text']);
    if (text.isNotEmpty) _apple = LyricDocument.parse(text, allowTiming: false);
  }

  void _changed() {
    if (mounted) setState(_receive);
  }

  @override
  void dispose() {
    widget.lookup.cancel();
    _cancelTranslation();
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
      _notice = '';
    });
  }

  void _select(SavedLyrics value) {
    if (!current) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _panel = _Panel.reader;
      _notice = '';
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
        final existing = await r.savedLyrics!.read(r.lyricStorageKey!);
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

  Future<void> _save({bool remove = false}) async {
    if (_busy || !current || !canStore || _chosen == null) return;
    final file = r.lyricStorageKey!;
    final data = SavedLyrics(
      _chosen!.document,
      _chosen!.source,
      offsetMs: _offset,
    );
    setState(() => _busy = true);
    final success = remove
        ? await r.savedLyrics!.remove(file)
        : await r.savedLyrics!.save(file, data);
    if (!mounted || !current) return;
    setState(() {
      _busy = false;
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

  String get _status => switch (textValue(_received?['code'])) {
    'PHONE_ONLY' =>
      'Find a recording online or add your own lyrics. Saved songs open here offline.',
    'UI_BUSY' => 'Finish the current library action, then open Lyrics again.',
    'UI_SCREEN_UNLOCK_REQUIRED' =>
      'Unlock the player to read Apple Music lyrics.',
    'EXPIRED_ITEM' =>
      'The track changed. Open Lyrics again for the current song.',
    'SOURCE_TIMEOUT' => 'The player didn’t answer. Try Lyrics again.',
    'UI_FOREGROUND_REQUIRED' || 'UI_ACTION_INTERRUPTED' =>
      'Apple Music couldn’t open its lyrics panel. Check the player for a prompt.',
    _ =>
      'Apple Music didn’t show lyrics for this track. Try a different version or add your own.',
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

  Widget _row(IconData icon, String name, VoidCallback? tap, {String? hint}) =>
      ListTile(
        textColor: Colors.white,
        iconColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        minLeadingWidth: 24,
        leading: Icon(icon, size: 22),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: hint == null
            ? null
            : Text(hint, style: const TextStyle(color: Colors.white70)),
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
    final next = r.lyricViewKey;
    final same = next.isNotEmpty && next == widget.track;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          same
              ? 'Lyrics were cleared when you left this view.'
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
            ],
          ],
          const Divider(color: Colors.white24),
          _row(
            CupertinoIcons.search,
            _searchAction,
            live ? null : () => _open(_Panel.search),
            hint: _versions == null
                ? 'Check other recordings on LRCLIB.'
                : 'Reopen your last results for this song.',
          ),
          _row(
            CupertinoIcons.doc_text,
            'Add lyrics',
            live ? null : () => _open(_Panel.paste),
            hint: 'Use plain text or timed LRC.',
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
                  ? 'Reading lyrics from Apple Music'
                  : 'Checking saved lyrics…',
            ),
          ] else ...[
            Text(
              _received?['code'] == 'PHONE_ONLY'
                  ? 'Lyrics for this song'
                  : 'No lyrics from the player',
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
          _row(
            CupertinoIcons.search,
            _searchAction,
            live ? null : () => _open(_Panel.search),
          ),
          _row(
            CupertinoIcons.doc_text,
            'Add lyrics',
            live ? null : () => _open(_Panel.paste),
          ),
        ],
      );
    }
    final caption = own
        ? [
            _chosen!.source == 'import' ? 'Your lyrics' : 'LRCLIB',
            if (stored) 'Offline',
            words.timed
                ? r.progress.hasCurrentPosition
                      ? 'Synced'
                      : 'Waiting for timing'
                : 'Plain text',
          ].join(' · ')
        : _received?['excerpt'] == true
        ? 'Visible lines on the player'
        : 'Apple Music · Plain text';
    return LyricReader(
      remote: r,
      document: words,
      offset: _offset,
      translation: _translation,
      size: _size,
      caption: caption,
      credits: own ? '' : textValue(_received?['credits']),
      ios: widget.ios,
    );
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
              ] else if (reading && active && !short && doc != null) ...[
                if (!large &&
                    screen.width >= 300 &&
                    screen.height >= 500 &&
                    r.progress.hasCurrentPosition)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(23, 9, 23, 4),
                    child: ElapsedTime(remote: r, lyrics: true),
                  ),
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
                      _readerAction(
                        CupertinoIcons.search,
                        _searchAction,
                        _versions == null ? 'Find online' : 'Versions',
                        _busy ? null : () => _open(_Panel.search),
                      ),
                      _readerAction(
                        CupertinoIcons.doc_text,
                        'Add lyrics',
                        'Add lyrics',
                        _busy ? null : () => _open(_Panel.paste),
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
                  if (art != null)
                    ClipRect(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 54,
                          sigmaY: 54,
                          tileMode: TileMode.clamp,
                        ),
                        child: Image.memory(
                          art,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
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
