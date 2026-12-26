import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'lyric_store.dart';
import 'remote.dart';

/// One tap lists recordings. A second tap explicitly requests one .lrc.
/// Leaving this panel cancels its read without closing the song reader.
class LyricVersionsOnPlayer extends StatefulWidget {
  const LyricVersionsOnPlayer({
    super.key,
    required this.remote,
    required this.session,
    required this.rememberChoice,
    required this.onSelect,
    required this.onAdd,
  });
  final Remote remote;
  final Object session;
  final bool rememberChoice;
  final ValueChanged<SavedLyrics> onSelect;
  final VoidCallback onAdd;

  @override
  State<LyricVersionsOnPlayer> createState() => _VersionsOnPlayerState();
}

class _VersionsOnPlayerState extends State<LyricVersionsOnPlayer> {
  final _scroll = ScrollController();
  MusicLyricPage? _page;
  String? _message;
  Object? _ticket;
  MusicLyricChoice? _opening;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    final ticket = _ticket;
    if (ticket != null) widget.remote.cancelMusicVersions(ticket);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load([MusicLyricChoice? choice]) async {
    final r = widget.remote;
    if (_ticket != null || r.lyricSession != widget.session) return;
    final ticket = Object();
    setState(() {
      _ticket = ticket;
      _opening = choice;
      _message = null;
      if (choice == null) _page = null;
    });
    final page = choice == null
        ? await r.listMusicVersions(widget.session, ticket)
        : _page;
    final version = choice == null
        ? null
        : await r.openMusicVersion(widget.session, ticket, choice);
    if (!mounted || r.lyricSession != widget.session || _ticket != ticket) {
      return;
    }
    setState(() {
      _ticket = null;
      _opening = null;
      _page = page;
      if (page == null) {
        _message = 'Couldn’t check Music. Try again when the player is ready.';
      } else if (choice != null && version == null) {
        _message =
            'Couldn’t open this file. Try a different recording or reload the list.';
      }
    });
    if (version != null) {
      widget.onSelect(version);
    } else if (_message != null && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final choices = page?.choices ?? const <MusicLyricChoice>[];
    final song = widget.remote.lyricSong;
    final busy = _ticket != null;
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        const Text(
          'Find in Music',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 25),
        ),
        const SizedBox(height: 8),
        if (song.album.isNotEmpty)
          Text(
            'Current album · ${song.album}',
            style: const TextStyle(fontSize: 16, color: Color(0xffbaeaff)),
          ),
        if (choices.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            widget.rememberChoice
                ? 'Your choice is saved offline for this recording on this iPhone.'
                : 'Choose lyrics for this recording. Playback stays the same.',
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ],
        const SizedBox(height: 18),
        if (busy && _opening == null) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 16),
          const Text('Checking this artist’s folders…'),
        ],
        if (_message != null)
          Semantics(liveRegion: true, child: Text(_message!)),
        if (page != null && choices.isEmpty && !busy) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              page.limited
                  ? 'The search stopped early. No match in the folders checked.'
                  : 'No matching .lrc file in this artist’s folders.',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Add a timed .lrc file from this phone for synced lyrics. '
            'Keep Lyrics open to follow the next song.',
            style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.4),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: widget.onAdd,
              icon: const Icon(CupertinoIcons.doc_text),
              label: const Text('Add from phone'),
            ),
          ),
        ],
        if (choices.isNotEmpty && page?.limited == true)
          const Text(
            'Only part of this artist’s library was checked.',
            style: TextStyle(color: Colors.white70),
          ),
        if (_message != null ||
            (!busy && (choices.isEmpty || page?.limited == true)))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: busy ? null : () => _load(),
              icon: const Icon(CupertinoIcons.refresh),
              label: const Text('Reload list'),
            ),
          ),
        for (final choice in choices) ...[
          const Divider(height: 1, color: Colors.white12),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              vertical: 5,
              horizontal: 1,
            ),
            title: Text(
              choice.album,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              [
                if (choice.disc.isNotEmpty) choice.disc,
                choice.name,
              ].join(' · '),
            ),
            trailing: choice == _opening
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(
                    CupertinoIcons.doc_text,
                    color: Colors.white70,
                    size: 21,
                  ),
            onTap: busy ? null : () => _load(choice),
          ),
        ],
      ],
    );
  }
}
