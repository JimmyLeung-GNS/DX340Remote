import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'lyric_lookup.dart';
import 'lyric_store.dart';
import 'lyrics.dart';

/// One response, held only while this song's reader is in the foreground.
typedef LyricVersions = ({
  String title,
  String artist,
  List<LyricMatch> matches,
});

/// This form is inside the track-bound reader, so revoking access or leaving
/// the app discards the fields and search results as well as the visible text.
class LyricSources extends StatefulWidget {
  const LyricSources({
    super.key,
    required this.song,
    required this.importing,
    required this.onSelect,
    required this.current,
    required this.lookup,
    required this.pickFile,
    this.fileError,
    required this.versions,
    required this.onVersions,
  });
  final SongQuery song;
  final bool importing;
  final ValueChanged<SavedLyrics> onSelect;
  final bool Function() current;
  final LyricLookup lookup;
  final VoidCallback? pickFile;
  final String? fileError;
  final LyricVersions? versions;
  final ValueChanged<LyricVersions?> onVersions;
  @override
  State<LyricSources> createState() => _LyricSourcesState();
}

class _LyricSourcesState extends State<LyricSources> {
  late final _title = TextEditingController(
    text: widget.versions?.title ?? widget.song.title,
  );
  late final _artist = TextEditingController(
    text: widget.versions?.artist ?? widget.song.artist,
  );
  final _words = TextEditingController();
  late List<LyricMatch> _matches = widget.versions?.matches ?? const [];
  late bool _editing = _matches.isEmpty;
  late String? _notice = widget.fileError;
  bool _busy = false;
  Object _ticket = Object();

  @override
  void didUpdateWidget(LyricSources oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fileError != oldWidget.fileError) _notice = widget.fileError;
  }

  void _reset() {
    _ticket = Object();
    widget.lookup.cancel();
    if (!widget.importing && widget.current()) widget.onVersions(null);
    if (_busy || _matches.isNotEmpty || _notice != null) {
      setState(() {
        _matches = [];
        _notice = null;
        _busy = false;
      });
    }
  }

  @override
  void dispose() {
    widget.lookup.cancel();
    _title.dispose();
    _artist.dispose();
    _words.dispose();
    super.dispose();
  }

  void _paste() {
    if (!widget.current()) return;
    final doc = LyricDocument.parse(_words.text);
    if (doc == null) {
      setState(
        () => _notice =
            'Add readable text or LRC with up to 600 lines and 64 KB.',
      );
      return;
    }
    widget.onSelect(SavedLyrics(doc, 'import'));
  }

  Future<void> _search() async {
    if (!widget.current() || _busy) return;
    FocusScope.of(context).unfocus();
    final ticket = _ticket = Object();
    widget.onVersions(null);
    setState(() {
      _busy = true;
      _matches = [];
      _notice = null;
    });
    try {
      final results = await widget.lookup.search(
        SongQuery(
          _title.text.trim(),
          _artist.text.trim(),
          widget.song.album,
          widget.song.durationMs,
        ),
      );
      if (!mounted || !widget.current() || ticket != _ticket) return;
      if (results.isNotEmpty) {
        widget.onVersions((
          title: _title.text,
          artist: _artist.text,
          matches: results,
        ));
      }
      setState(() {
        _matches = results;
        _editing = results.isEmpty;
        if (_matches.isEmpty) {
          _notice =
              'No lyrics found. Try a shorter title or leave the artist blank.';
        }
      });
    } on LookupFailure catch (issue) {
      if (mounted && ticket == _ticket) setState(() => _notice = issue.message);
    } finally {
      if (mounted && ticket == _ticket) setState(() => _busy = false);
    }
  }

  String _duration(int ms) =>
      '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    Widget field(
      String label,
      TextEditingController controller, {
      bool words = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: TextField(
        key: ValueKey(label),
        controller: controller,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        minLines: words ? 5 : 1,
        maxLines: words ? 12 : 1,
        maxLength: words ? LyricDocument.maxBytes : 512,
        onChanged: (_) => _reset(),
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          labelStyle: const TextStyle(color: Colors.white70),
          filled: true,
          fillColor: Colors.white10,
          border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
    return ListView(
      // A search button near the bottom of a scrolled form must not open
      // halfway through the results. Preserve the form on an empty response.
      key: ValueKey((widget.importing, _editing)),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Text(
          widget.importing
              ? 'Add your lyrics'
              : _editing
              ? 'Find lyrics'
              : 'Versions',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 26,
            letterSpacing: -.5,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.importing) ...[
          OutlinedButton.icon(
            onPressed: widget.pickFile,
            icon: const Icon(CupertinoIcons.folder),
            label: const Text('Open LRC or TXT file'),
          ),
          const SizedBox(height: 10),
          if (_notice != null)
            Semantics(liveRegion: true, child: Text(_notice!))
          else
            const Text(
              'Open a UTF-8 file or paste plain text or timed LRC. Give two lines the same timestamp to show both languages together.',
            ),
          field('Text or LRC', _words, words: true),
        ] else if (!_editing) ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            children: [
              Text(
                [
                  _title.text,
                  _artist.text,
                ].where((s) => s.isNotEmpty).join(' · '),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70),
              ),
              TextButton(
                onPressed: () => setState(() => _editing = true),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('Edit search'),
              ),
            ],
          ),
        ] else ...[
          const Text(
            'Search sends just the title and artist below to LRCLIB over the phone’s internet connection. Choose the right recording to open it.',
          ),
          field('Song title', _title),
          field('Artist', _artist),
        ],
        const SizedBox(height: 16),
        if (widget.importing || _editing)
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 50),
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xff152345),
              disabledBackgroundColor: Colors.white24,
              disabledForegroundColor: Colors.white,
            ),
            onPressed: _busy
                ? null
                : widget.importing
                ? _paste
                : _search,
            child: Text(
              widget.importing
                  ? 'Use these lyrics'
                  : _busy
                  ? 'Searching…'
                  : 'Search LRCLIB',
            ),
          ),
        const SizedBox(height: 18),
        if (!widget.importing && _notice != null)
          Semantics(liveRegion: true, child: Text(_notice!)),
        if (_matches.isNotEmpty)
          Text(
            'Choose a version${widget.song.durationMs > 0 ? ' · Player ${_duration(widget.song.durationMs)}' : ''}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        for (final match in _matches)
          ListTile(
            key: ValueKey(match.id),
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
            textColor: Colors.white,
            iconColor: Colors.white70,
            title: Text(
              match.song.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              [
                [
                  match.song.artist,
                  match.song.album,
                ].where((v) => v.isNotEmpty).join(' · '),
                '${match.document.timed ? 'Synced' : 'Plain text'} · ${_duration(match.song.durationMs)}'
                    '${widget.song.durationMs > 0 && (match.song.durationMs - widget.song.durationMs).abs() > 2000 ? ' · Different length' : ''}',
              ].join('\n'),
              style: const TextStyle(color: Colors.white70),
            ),
            trailing: const Icon(CupertinoIcons.chevron_forward, size: 17),
            onTap: () {
              if (widget.current() && _matches.contains(match)) {
                widget.onSelect(
                  SavedLyrics(match.document, 'lrclib:${match.id}'),
                );
              }
            },
          ),
      ],
    );
  }
}
