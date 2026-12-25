import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'remote.dart';
import 'ios_style.dart';

/// Only reads the open Apple Music section. Progress stays in the navigation
/// bar so the song under a finger never moves when a page finishes.
class SaveCovers extends StatefulWidget {
  const SaveCovers({
    super.key,
    required this.remote,
    required this.ios,
    this.compact = false,
  });
  final Remote remote;
  final bool ios;
  final bool compact;

  @override
  State<SaveCovers> createState() => _SaveCoversState();
}

class _SaveCoversState extends State<SaveCovers> {
  Timer? _timer;
  String? _result;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _save() async {
    final remote = widget.remote;
    final location = remote.listLocation;
    if (location == null || !remote.canSaveSection) return;
    FocusScope.of(context).unfocus();
    final ok = await remote.saveSection(location);
    if (!ok || !mounted || location != remote.listLocation) return;
    setState(() {
      _result = remote.temporaryCovers
          ? 'Check Setup'
          : remote.covers.savedCount == 0
          ? 'No covers'
          : '${remote.covers.savedCount} on phone';
    });
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _result = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final remote = widget.remote;
    final working = remote.savingSection;
    if (!working && !remote.canSaveSection && _result == null) {
      return const SizedBox.shrink();
    }
    final progress = '${remote.coverPage}/${Remote.coverPageLimit}';
    final hint = working
        ? 'Stop saving covers'
        : _result != null
        ? remote.temporaryCovers
              ? 'Some covers are temporary. Check Setup.'
              : remote.savedCovers
        : 'Save covers from up to four more pages of ${remote.appleSection}';
    final title = working ? 'Stop $progress' : _result ?? 'Save covers';
    final compact =
        widget.compact ||
        (remote.hasSongSearch && widget.ios) ||
        MediaQuery.sizeOf(context).width <
            360 + (remote.hasSongSearch ? 48 : 0) ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    final action = working
        ? remote.stopSavingSection
        : _result == null && remote.canSaveSection
        ? _save
        : null;
    final label = working ? '$hint, page $progress' : hint;
    final child = compact
        ? Icon(
            working
                ? Icons.stop_circle_outlined
                : _result == null
                ? Icons.download_outlined
                : remote.temporaryCovers || remote.covers.savedCount == 0
                ? Icons.info_outline
                : Icons.check_circle_outline,
          )
        : Text(
            title,
            style: const TextStyle(fontSize: 14),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    return Semantics(
      label: label,
      button: action != null,
      enabled: action == null ? null : true,
      onTap: action,
      liveRegion: working || _result != null,
      excludeSemantics: true,
      child: Tooltip(
        message: hint,
        child: SizedBox(
          width: compact ? 48 : 110,
          child: action == null
              ? Center(child: child)
              : widget.ios
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: action,
                  child: child,
                )
              : TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: action,
                  child: child,
                ),
        ),
      ),
    );
  }
}

const _sectionIcons = [
  Icons.queue_music,
  Icons.person_outline,
  Icons.album_outlined,
  Icons.music_note_outlined,
];

/// Alternate destinations are fresh section reads. Never recover an item
/// identifier, a search query or a playback request from an expired page.
class AppleDownloads extends StatelessWidget {
  const AppleDownloads({
    super.key,
    required this.ios,
    required this.section,
    required this.action,
  });
  final bool ios;
  final String section;
  final VoidCallback? Function(String) action;

  @override
  Widget build(BuildContext context) {
    final ink = PhoneInk(context);
    final colors = Theme.of(context).colorScheme;
    final accent = ios ? ink.accent : colors.primary;
    final compact = MediaQuery.textScalerOf(context).scale(17) > 32;
    final names = Remote.appleSections.where((name) => name != section);
    Widget row(String name) {
      final index = Remote.appleSections.indexOf(name);
      final tap = action(name);
      final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              if (!compact) ...[
                Icon(_sectionIcons[index], color: accent),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    color: ios ? ink.text : colors.onSurface,
                    fontSize: 17,
                  ),
                ),
              ),
              if (!compact)
                Icon(
                  ios ? CupertinoIcons.chevron_forward : Icons.chevron_right,
                  size: ios ? 16 : 22,
                  color: ios ? ink.secondary : colors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      );
      return Semantics(
        key: ValueKey(name),
        button: true,
        enabled: tap != null,
        label: 'Open $name',
        excludeSemantics: true,
        onTap: tap,
        child: ios
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: tap,
                child: body,
              )
            : InkWell(onTap: tap, child: body),
      );
    }

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final name in names) ...[
          if (name != names.first)
            Divider(
              height: 1,
              indent: compact ? 14 : 50,
              color: ios ? ink.line : colors.outlineVariant,
            ),
          row(name),
        ],
      ],
    );
    return ios
        ? DecoratedBox(decoration: ink.surface(radius: 16), child: list)
        : Material(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: list,
          );
  }
}

/// Only opens a specific section in the player's Downloaded library. These
/// buttons never start catalog searches or change the user's downloads.
class AppleSections extends StatelessWidget {
  const AppleSections({super.key, required this.remote, required this.ios});
  final Remote remote;
  final bool ios;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = ios
        ? CupertinoTheme.of(context).primaryColor
        : colors.primary;
    return LayoutBuilder(
      builder: (context, box) {
        final compact =
            box.maxWidth < 330 ||
            MediaQuery.textScalerOf(context).scale(14) > 16;
        final location = remote.sectionLocation;
        Widget tab(int i) {
          final name = Remote.appleSections[i];
          final selected = name == remote.appleSection;
          final enabled = remote.canNavigateLibrary && remote.can('canBrowse');
          void open() {
            if (identical(location, remote.sectionLocation)) {
              unawaited(remote.openSection(name));
            }
          }

          final tap = enabled ? open : null;
          final active = remote.openingDestination == name;
          final color = active || selected
              ? accent
              : enabled
              ? colors.onSurfaceVariant
              : Theme.of(context).disabledColor;
          final label = compact
              ? Icon(_sectionIcons[i], color: color, size: 23)
              : Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                );
          return Expanded(
            child: Semantics(
              label: name,
              button: true,
              selected: selected,
              enabled: enabled,
              excludeSemantics: true,
              onTap: tap,
              child: DecoratedBox(
                decoration: ios
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        color: selected || active
                            ? PhoneInk(context).tint
                            : null,
                        border: selected
                            ? Border.all(color: accent.withValues(alpha: .22))
                            : null,
                      )
                    : BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: active || selected
                                ? accent
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                child: ios
                    ? CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: tap,
                        child: label,
                      )
                    : TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: tap,
                        child: label,
                      ),
              ),
            ),
          );
        }

        return Row(
          key: ObjectKey(location),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < Remote.appleSections.length; i++) tab(i),
          ],
        );
      },
    );
  }
}

/// Covers are display-only. A missing or rejected thumbnail can never hide a row
/// or change its action. Titles and actions always come from the live source.
class Cover extends StatelessWidget {
  const Cover(
    this.bytes, {
    super.key,
    required this.size,
    this.round = false,
    this.icon = Icons.music_note_rounded,
    this.seed = 0,
  });
  final Uint8List? bytes;
  final double size;
  final bool round;
  final IconData icon;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fallback = Theme.of(context).platform == TargetPlatform.iOS
        ? RecordSleeve(size: size, icon: icon, seed: seed)
        : ColoredBox(
            color: colors.surfaceContainerHighest,
            child: Center(
              child: Icon(
                icon,
                size: (size * .5).clamp(16, 48),
                color: colors.onSurfaceVariant,
              ),
            ),
          );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            round
                ? size / 2
                : size < 70
                ? 9
                : 14,
          ),
          child: bytes == null
              ? fallback
              : Image.memory(
                  bytes!,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, error, trace) => fallback,
                ),
        ),
      ),
    );
  }
}

/// Connects the navigation bar to the current Apple Music list. Publish
/// only when the phone crosses the scroll threshold or restores a list.
class AppleListController extends ValueNotifier<Object?> {
  AppleListController() : super(null);

  final _list = ScrollController();
  final _focus = FocusNode();
  // Read only the mounted rows when the owner requests artwork. A tall
  // title, text scaling or a partially visible row changes the offset, so
  // estimating the first song from a fixed row height isn't reliable.
  final _tiles = <int, GlobalKey>{};
  Object? _visibleList;

  Key _tile(Object? location, int index) {
    if (_visibleList != location) {
      _visibleList = location;
      _tiles.clear();
    }
    return _tiles.putIfAbsent(index, GlobalKey.new);
  }

  List<int> visibleRows(Object location) {
    if (location != _visibleList || _list.positions.length != 1) {
      return const [];
    }
    final result = <int>[];
    for (final entry in _tiles.entries) {
      final context = entry.value.currentContext;
      final box = context?.findRenderObject();
      if (context == null ||
          box is! RenderBox ||
          !box.attached ||
          !box.hasSize) {
        continue;
      }
      final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
      if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
        continue;
      }
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (y < viewport.size.height && y + box.size.height > 0) {
        result.add(entry.key);
      }
    }
    return result..sort();
  }

  void _observe(Object? location, ScrollMetrics metrics) {
    value = metrics.extentBefore > 64 ? location : null;
  }

  void reveal(
    Object location,
    bool Function() current, {
    required bool focusSearch,
    required VoidCallback beforeJump,
  }) {
    if (!identical(location, value) ||
        !current() ||
        _list.positions.length != 1) {
      return;
    }
    beforeJump();
    _list.jumpTo(_list.position.minScrollExtent);
    if (!focusSearch) return;
    // A lazy list may need a frame to mount its first row again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (current() &&
          _list.positions.length == 1 &&
          _list.position.extentBefore == 0 &&
          _focus.context != null) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _tiles.clear();
    _list.dispose();
    _focus.dispose();
    super.dispose();
  }
}

class AppleLibrary extends StatefulWidget {
  static const bottomPadding = 32.0;
  const AppleLibrary({
    super.key,
    required this.remote,
    required this.ios,
    required this.location,
    required this.onNext,
    required this.footer,
    this.listController,
  });
  final AppleListController? listController;
  final Remote remote;
  final bool ios;
  final Object location;
  final ValueChanged<ScrollMetrics> onNext;
  final List<Widget> footer;
  @override
  State<AppleLibrary> createState() => _AppleLibraryState();
}

class _AppleLibraryState extends State<AppleLibrary> {
  Remote get remote => widget.remote;
  final _search = TextEditingController();
  late final Object? _location;
  String _query = '';
  bool _suggestSearch = false;
  bool get _albums => remote.appleLayout == 'albums';
  bool get _artists => remote.appleLayout == 'artists';
  bool get _tracks => remote.appleLayout == 'tracks';
  bool get _playlists => remote.appleLayout == 'playlists';
  bool get _detail => remote.appleSection.isEmpty && _tracks;
  bool get _draft => _search.text.trim() != remote.songQuery;

  // Keep the header at its original height if the list expires under a
  // finger. Only live search may send a query, even when text is retained.
  bool get _showSongSearch =>
      remote.hasSongSearch ||
      (remote.libraryInvalidated &&
          remote.appleSection == 'Songs' &&
          remote.library['appleSongSearch'] == true);

  @override
  void initState() {
    super.initState();
    _location = remote.listLocation;
    _search.text = remote.songQuery;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _filter(String value) {
    final next = value.trim();
    remote.editAppleFilter(_location, filtering: next != remote.songQuery);
    setState(() {
      _query = next == remote.songQuery ? '' : next.toLowerCase();
      // Hold the hint steady while the source moves during a lookup.
      _suggestSearch =
          _query.isNotEmpty &&
          remote.hasSongSearch &&
          Remote.validSongQuery(next) &&
          remote.preferDownloadSearch(remote.libraryRows.indexWhere(_matches));
    });
  }

  void _submit(String value) {
    if (!mounted) return;
    final location = _location;
    if (!identical(location, remote.listLocation)) return;
    FocusScope.of(context).unfocus();
    if (location != null && remote.hasSongSearch) {
      unawaited(remote.searchSongs(location, value));
    }
  }

  Widget _searchAction(String label, IconData icon, String value) {
    // Bind the button to the list and draft which were visible at build time.
    final location = remote.listLocation;
    final draft = _search.text;
    final key = ValueKey((remote.listIdentity, label));
    final action = location == null || !remote.canSearchSongs
        ? null
        : () {
            if (!mounted ||
                !identical(location, remote.listLocation) ||
                draft != _search.text) {
              return;
            }
            _submit(value);
          };
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 6),
        Flexible(child: Text(label)),
      ],
    );
    return widget.ios
        ? CupertinoButton(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onPressed: action,
            child: child,
          )
        : TextButton(key: key, onPressed: action, child: child);
  }

  Widget _searchActions() {
    final value = _search.text.trim();
    final valid = Remote.validSongQuery(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            if (_draft && value.isNotEmpty && valid)
              _searchAction(
                'Search downloads',
                widget.ios ? CupertinoIcons.search : Icons.search,
                value,
              ),
            if (remote.songQuery.isNotEmpty)
              _searchAction(
                'All songs',
                widget.ios ? CupertinoIcons.music_note_list : Icons.queue_music,
                '',
              ),
          ],
        ),
        if (!valid)
          Text(
            value.length > 96
                ? 'Use up to 96 characters to search downloads.'
                : 'Use a single line of plain text to search downloads.',
          ),
        if (_draft && remote.songQuery.isNotEmpty)
          Text('Current results for “${remote.songQuery}”'),
      ],
    );
  }

  Widget _field() {
    final section = remote.appleSection;
    final title = section.isEmpty ? 'Search this list' : 'Search in $section';
    if (widget.ios) {
      return PhoneSearchField(
        controller: _search,
        focusNode: widget.listController?._focus,
        onChanged: _filter,
        placeholder: title,
        onSubmitted: _submit,
      );
    }
    return TextField(
      controller: _search,
      focusNode: widget.listController?._focus,
      onChanged: _filter,
      onSubmitted: _submit,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        prefixIcon: const Icon(Icons.search),
        hintText: title,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: 12,
        ),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.cancel_outlined),
                onPressed: () {
                  _search.clear();
                  _filter('');
                },
              ),
        border: OutlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _songSearchField() {
    final query =
        _showSongSearch &&
            _search.text.isEmpty &&
            remote.missingLibraryCovers == 0
        ? remote.missingCoverQuery
        : '';
    if (!_showSongSearch) return _field();
    final identity = remote.listIdentity;
    // A shortcut only prepares an editable local filter. The existing
    // Search downloads button is the sole way to send it to the player.
    void prepare() {
      if (!mounted ||
          !identical(remote.listIdentity, identity) ||
          !identical(remote.listLocation, _location) ||
          _search.text.isNotEmpty ||
          remote.missingCoverQuery != query) {
        return;
      }
      _search.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
      _filter(query);
    }

    final action = remote.canSearchSongs ? prepare : null;
    return Row(
      children: [
        Expanded(child: _field()),
        if (query.isNotEmpty) const SizedBox(width: 4),
        if (query.isNotEmpty && widget.ios)
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: action,
            child: const Icon(
              CupertinoIcons.photo_on_rectangle,
              semanticLabel: 'Find missing covers',
            ),
          )
        else if (query.isNotEmpty)
          IconButton(
            tooltip: 'Find missing covers',
            onPressed: action,
            icon: const Icon(Icons.image_search_outlined),
          ),
      ],
    );
  }

  VoidCallback? _select(int i, {PlaylistAction? playlist}) {
    final identity = remote.listIdentity;
    final row = remote.libraryRows[i];
    if (identity == null ||
        remote.busy ||
        remote.libraryInvalidated ||
        !remote.assistedReady ||
        !remote.can('canBrowse') ||
        (row['browsable'] != true &&
            !(row['playable'] == true && remote.can('canPlayItem')))) {
      return null;
    }
    return () {
      FocusScope.of(context).unfocus();
      remote.activateRow(identity, i, row, playlist: playlist);
    };
  }

  Widget _playlistButtons() {
    final colors = Theme.of(context).colorScheme;
    final accent = CupertinoTheme.of(context).primaryColor;
    Widget button(PlaylistAction action) {
      final play = action == PlaylistAction.start;
      final tap = _select(0, playlist: action);
      final waiting = remote.playlistPending(action);
      final label = play ? 'Play from start' : 'Shuffle';
      final icon = widget.ios
          ? (play ? CupertinoIcons.play_fill : CupertinoIcons.shuffle)
          : (play ? Icons.play_arrow_rounded : Icons.shuffle_rounded);
      final content = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 20,
            child: waiting
                ? const Center(
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    ),
                  )
                : Icon(icon, size: 20),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      );
      const padding = EdgeInsets.symmetric(vertical: 10, horizontal: 8);
      return Semantics(
        key: ValueKey((remote.listIdentity, action)),
        label: play ? 'Play from beginning' : 'Shuffle playlist',
        value: waiting ? 'Starting' : null,
        button: true,
        enabled: tap != null,
        onTap: tap,
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: widget.ios
              ? CupertinoButton(
                  onPressed: tap,
                  padding: padding,
                  borderRadius: BorderRadius.circular(12),
                  color: play ? accent : PhoneInk(context).tint,
                  foregroundColor: play
                      ? CupertinoTheme.of(context).primaryContrastingColor
                      : accent,
                  child: content,
                )
              : FilledButton(
                  onPressed: tap,
                  style: FilledButton.styleFrom(
                    backgroundColor: play
                        ? colors.onSurface
                        : colors.secondaryContainer,
                    foregroundColor: play
                        ? colors.surface
                        : colors.onSecondaryContainer,
                    minimumSize: const Size(0, 48),
                    padding: padding,
                  ),
                  child: content,
                ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final start = button(PlaylistAction.start);
        final shuffle = button(PlaylistAction.shuffle);
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (bounds.maxWidth < 294 * scale || scale > 1.35) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [start, const SizedBox(height: 8), shuffle],
          );
        }
        return Row(
          children: [
            Expanded(flex: 6, child: start),
            const SizedBox(width: 10),
            Expanded(flex: 5, child: shuffle),
          ],
        );
      },
    );
  }

  Widget _collection() {
    final title = textValue(remote.library['title']);
    final cover = remote.collectionCover;
    // A short playlist name is already in the iPhone navigation bar.
    // Keep the full label when a compact title could be truncated.
    final barHasTitle =
        widget.ios &&
        remote.hasPlaylistActions &&
        !remote.expectCollectionCover &&
        cover == null &&
        title.length <= 12 &&
        MediaQuery.sizeOf(context).width >= 375 &&
        MediaQuery.textScalerOf(context).scale(16) <= 19;
    final first = remote.libraryRows.firstOrNull;
    final canStart = first?['playable'] == true && remote.fromBeginning;
    final play = canStart ? _select(0) : null;
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        const SizedBox(height: 10),
        if (cover != null || remote.expectCollectionCover) ...[
          Cover(cover, size: 144),
          const SizedBox(height: 14),
        ],
        if (!barHasTitle)
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        if (remote.hasPlaylistActions) ...[
          if (!barHasTitle) const SizedBox(height: 10),
          _playlistButtons(),
        ] else if (canStart) ...[
          const SizedBox(height: 10),
          KeyedSubtree(
            key: ValueKey((remote.listIdentity, 'playFirst')),
            child: widget.ios
                ? CupertinoButton.filled(
                    onPressed: play,
                    padding: const EdgeInsets.symmetric(horizontal: 38),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.play_fill, size: 19),
                        SizedBox(width: 6),
                        Flexible(child: Text('Play first song')),
                      ],
                    ),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.onSurface,
                      foregroundColor: colors.surface,
                      minimumSize: const Size(148, 48),
                    ),
                    onPressed: play,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play first song'),
                  ),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _row(int i, {double? gridWidth}) {
    final entry = remote.libraryRows[i];
    final title = textValue(entry['title']);
    final subtitle = textValue(entry['subtitle']);
    final onTap = _select(i);
    final pending = remote.rowPending(i);
    final colors = Theme.of(context).colorScheme;
    final accent = widget.ios
        ? CupertinoTheme.of(context).primaryColor
        : colors.primary;
    final grid = gridWidth != null;
    final number = entry['trackNumber'];
    final numbered = remote.library['albumTracks'] == true && _detail;
    final cover = numbered
        ? SizedBox.square(
            dimension: 43,
            child: Center(
              child: number is int && number > 0 && number <= 10000
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$number',
                        style: TextStyle(
                          fontSize: 15,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Icon(
                      Icons.music_note_rounded,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
            ),
          )
        : Cover(
            remote.thumbnail(entry),
            seed: title.hashCode,
            size:
                gridWidth ??
                (_playlists
                    ? 56
                    : _artists
                    ? 48
                    : 43),
            round: _artists,
            icon: _playlists
                ? Icons.queue_music
                : _artists
                ? Icons.person
                : Icons.music_note_rounded,
          );
    final detail = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.isEmpty ? 'Untitled' : title,
          maxLines: grid ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: grid ? 15 : 16,
            color: pending ? accent : colors.onSurface,
            fontWeight: widget.ios ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
          ),
      ],
    );
    final wait = SizedBox.square(
      dimension: 19,
      child: CircularProgressIndicator.adaptive(
        strokeWidth: 2,
        backgroundColor: colors.surfaceContainerLow,
      ),
    );
    final content = grid
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [cover, if (pending) wait],
              ),
              const SizedBox(height: 6),
              detail,
            ],
          )
        : Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: cover,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: detail,
                ),
              ),
              if (pending) ...[
                const SizedBox(width: 6),
                wait,
              ] else if (entry['browsable'] == true && !_playlists && !_artists)
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            ],
          );
    // A changed list stays where it was while the user reaches Reload.
    // Distinguish expired controls from rows paused by a short pending tap.
    final visibleRow = remote.libraryInvalidated && !pending
        ? Opacity(opacity: .58, child: content)
        : content;
    final label = [
      if (numbered && number is int && number > 0 && number <= 10000)
        'Track $number',
      title,
      if (subtitle.isNotEmpty) subtitle,
      if (pending) 'Selection pending',
    ].join(', ');
    return Semantics(
      key: ValueKey((remote.listIdentity, i)),
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: widget.ios
          ? CupertinoButton(
              onPressed: onTap,
              padding: EdgeInsets.zero,
              child: visibleRow,
            )
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: visibleRow,
            ),
    );
  }

  bool _matches(Json item) =>
      textValue(item['title']).toLowerCase().contains(_query) ||
      textValue(item['subtitle']).toLowerCase().contains(_query);

  @override
  Widget build(BuildContext context) {
    final rows = remote.libraryRows;
    final filtered = _query.isNotEmpty;
    final indices = filtered
        ? [
            for (var i = 0; i < rows.length; i++)
              if (_matches(rows[i])) i,
          ]
        : null;
    int index(int i) => indices == null ? i : indices[i];
    final count = indices?.length ?? rows.length;
    final loaded = rows.length == 1
        ? '1 loaded song'
        : '${rows.length} loaded songs';
    final showDetail = _detail && !filtered;
    final showSearch = !_detail;
    final header = [
      if (showDetail) _collection(),
      if (showSearch)
        Padding(
          padding: const EdgeInsets.only(bottom: 12, top: 6),
          child: _songSearchField(),
        ),
      if (_showSongSearch && (filtered || remote.songQuery.isNotEmpty))
        _searchActions(),
      if (filtered) ...[
        if (_showSongSearch)
          Text(
            count == 0
                ? 'No matches in $loaded.'
                : _suggestSearch
                ? 'Search downloads may be faster.'
                : 'Showing matches in $loaded.',
          )
        else if (remote.listHasMore)
          Text(
            'Searching ${rows.length} loaded items. Clear search to browse further.',
          ),
        if (count == 0 && !_showSongSearch)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('No matching items.'),
          ),
      ],
    ];
    final footer = filtered ? const <Widget>[] : widget.footer;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth != 0) return false;
        // This notification also fires for a position restored by PageStorage.
        widget.listController?._observe(_location, n.metrics);
        if (!filtered) widget.onNext(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth != 0) return false;
          widget.listController?._observe(_location, n.metrics);
          if (filtered) return false;
          if (n is ScrollUpdateNotification && n.dragDetails != null ||
              n is ScrollStartNotification && n.dragDetails != null ||
              n is OverscrollNotification && n.dragDetails != null) {
            remote.userScrolled(1);
          }
          if (n is ScrollUpdateNotification ||
              n is OverscrollNotification ||
              n is ScrollEndNotification) {
            widget.onNext(n.metrics);
          }
          return false;
        },
        child: LayoutBuilder(
          builder: (context, bounds) {
            const gap = 14.0;
            final width = bounds.maxWidth - 36;
            final grid =
                _albums &&
                width >= 260 &&
                MediaQuery.textScalerOf(context).scale(16) <= 26;
            final columns = grid
                ? ((width + gap) / 175).floor().clamp(2, 5)
                : 1;
            final side = (width - gap * (columns - 1)) / columns;
            final length = (count / columns).ceil();
            return ListView.builder(
              // Filtering changes the rows, not the field being edited. Retain
              // the same EditableText and keyboard through the first keystroke.
              key: PageStorageKey(widget.location),
              controller: widget.listController?._list,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                18,
                6,
                18,
                AppleLibrary.bottomPadding,
              ),
              itemCount: header.length + length + footer.length,
              itemBuilder: (context, n) {
                if (n < header.length) return header[n];
                final k = n - header.length;
                if (k >= length) return footer[k - length];
                if (grid) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var j = 0; j < columns; j++) ...[
                          if (j != 0) const SizedBox(width: gap),
                          SizedBox(
                            width: side,
                            child: k * columns + j < count
                                ? _row(index(k * columns + j), gridWidth: side)
                                : null,
                          ),
                        ],
                      ],
                    ),
                  );
                }
                return Column(
                  key:
                      (_showSongSearch || _detail || _playlists) &&
                          !filtered &&
                          remote.songQuery.isEmpty &&
                          rows.length <= 350
                      ? widget.listController?._tile(_location, index(k))
                      : null,
                  children: [
                    _row(index(k)),
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      indent: _playlists
                          ? 70
                          : _artists
                          ? 62
                          : 57,
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
