import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'remote.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DX340App(remote: Remote(NativeBridge())));
}

class DX340App extends StatelessWidget {
  const DX340App({super.key, required this.remote});
  final Remote remote;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DX340 Remote',
    debugShowCheckedModeBanner: false,
    restorationScopeId: 'dx340',
    themeMode: ThemeMode.system,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: PhoneShell(remote: remote),
  );
}

class PhoneShell extends StatefulWidget {
  const PhoneShell({super.key, required this.remote});
  final Remote remote;
  @override
  State<PhoneShell> createState() => _PhoneShellState();
}

class _PhoneShellState extends State<PhoneShell>
    with WidgetsBindingObserver, RestorationMixin {
  final _tab = RestorableInt(0);
  bool _connectionHelp = false;
  Remote get remote => widget.remote;
  bool get apple => Theme.of(context).platform == TargetPlatform.iOS;
  static const _tabs = ['Player', 'Library', 'Queue', 'Setup'];
  static final _readableActionBlue =
      CupertinoDynamicColor.withBrightnessAndContrast(
        color: CupertinoColors.systemBlue.highContrastColor,
        darkColor: CupertinoColors.systemBlue.darkColor,
        highContrastColor: CupertinoColors.systemBlue.highContrastColor,
        darkHighContrastColor: CupertinoColors.systemBlue.darkHighContrastColor,
      );
  @override
  String get restorationId => 'phone_shell';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) =>
      registerForRestoration(_tab, 'tab');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(remote.start());
    if (kDebugMode) {
      remote.bridge
          .call('captureTab')
          .then((value) {
            final index = _tabs.indexWhere((tab) => tab.toLowerCase() == value);
            if (mounted && index >= 0) setState(() => _tab.value = index);
          })
          .catchError((Object _) {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    remote.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) unawaited(remote.invoke('resume'));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tab.dispose();
    remote.dispose();
    super.dispose();
  }

  void setup() => setState(() => _tab.value = 3);
  bool get hasNowPlaying =>
      remote.authorized && textValue(remote.state['title']).isNotEmpty;

  Widget playbackShortcut() {
    final playing = remote.state['playing'] == true;
    final name = playing ? 'Pause' : 'Play';
    final capability = playing ? 'canPause' : 'canPlay';
    final change = perform(
      remote.action(capability),
      () => remote.command('SET_PLAYING', {'playing': !playing}, capability),
    );
    final icon = playing ? Icons.pause : Icons.play_arrow;
    return SizedBox.square(
      key: ValueKey((remote.scope, remote.state['title'], playing)),
      dimension: 48,
      child: apple
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: change,
              child: Icon(icon, semanticLabel: name),
            )
          : IconButton(tooltip: name, onPressed: change, icon: Icon(icon)),
    );
  }

  Widget browsingPlaybackBar() {
    final hasTrack = hasNowPlaying;
    final title = hasTrack ? textValue(remote.state['title']) : 'Open Player';
    final artist = hasTrack
        ? textValue(remote.state['artist'])
        : remote.sourceName;
    // Reserve the artist line while metadata is still arriving. Otherwise
    // the last few rows can move under a finger when the viewport grows.
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (MediaQuery.textScalerOf(context).scale(16) <= 22.4)
          Text(
            artist.isEmpty ? ' ' : artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
    void open() => setState(() => _tab.value = 0);
    final metadata = Semantics(
      label: hasTrack
          ? 'Open Player, $title${artist.isEmpty ? '' : ', $artist'}'
          : 'Open Player',
      excludeSemantics: true,
      button: true,
      onTap: open,
      child: apple
          ? CupertinoButton(
              alignment: Alignment.centerLeft,
              onPressed: open,
              child: details,
            )
          : TextButton(
              onPressed: open,
              child: Align(alignment: Alignment.centerLeft, child: details),
            ),
    );
    return DecoratedBox(
      key: const ValueKey('browsing-playback-bar'),
      decoration: BoxDecoration(
        color: apple
            ? CupertinoColors.systemBackground.resolveFrom(context)
            : Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: apple
                ? CupertinoColors.separator.resolveFrom(context)
                : Theme.of(context).dividerColor,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Expanded(child: metadata),
            const SizedBox(width: 8),
            if (hasTrack)
              playbackShortcut()
            else
              const SizedBox.square(dimension: 48),
          ],
        ),
      ),
    );
  }

  Widget label(String text, {bool heading = false}) => Padding(
    padding: EdgeInsets.only(top: heading ? 24 : 8, bottom: 8),
    child: Semantics(
      header: heading,
      child: Text(
        text,
        style: heading
            ? Theme.of(context).textTheme.titleLarge
            : Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
  Widget action(String title, VoidCallback? onPressed, {IconData? icon}) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
        Flexible(child: Text(title, textAlign: TextAlign.center)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: apple
            ? CupertinoButton(onPressed: onPressed, child: child)
            : OutlinedButton(
                onPressed: onPressed,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: child,
                ),
              ),
      ),
    );
  }

  VoidCallback? perform(bool enabled, Future<dynamic> Function() callback) =>
      enabled
      ? () {
          unawaited(callback());
        }
      : null;
  void selectTab(int value) {
    if (_tab.value == value) return;
    setState(() => _tab.value = value);
    unawaited(remote.enterTab(value));
  }

  String get connectLabel => remote.hasSavedPlayer
      ? 'Connect to ${remote.savedPlayerName}'
      : 'Connect';

  Widget recovery(String purpose) {
    final phase = remote.connectionPhase;
    if (const {
      'busy',
      'approval',
      'searching',
      'choosing',
      'permission',
    }.contains(phase)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: setupView(),
      );
    }
    final direct = remote.hasSavedPlayer && {'idle', 'failed'}.contains(phase);
    final waiting = {
      'connecting',
      'retrying',
      'waiting',
      'preparing',
      'switching',
    }.contains(phase);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(switch (phase) {
            'bluetoothOff' => 'Bluetooth is off',
            'unsupported' => 'Bluetooth unavailable',
            'switching' => 'Switching control…',
            'moved' => 'Control moved to another device',
            'retrying' => 'Reconnecting to ${remote.savedPlayerName}…',
            'waiting' => 'Waiting for ${remote.savedPlayerName}',
            'connecting' => 'Connecting…',
            'preparing' => 'Preparing Bluetooth…',
            'failed' => 'Connection interrupted',
            _ => direct ? 'Ready to reconnect' : 'Connect your player',
          }, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        if (waiting) ...[
          const LinearProgressIndicator(),
          action('Cancel connection', perform(true, remote.cancelConnection)),
        ] else if (direct || phase == 'moved')
          primaryAction(
            connectLabel,
            perform(true, () => remote.connectPlayer(apple: apple)),
          )
        else if (phase == 'bluetoothOff' && !apple)
          primaryAction(
            'Turn on Bluetooth',
            perform(true, () => remote.invoke('enableBluetooth')),
          )
        else if (phase != 'unsupported' && !(phase == 'bluetoothOff' && apple))
          action('Open Setup', setup, icon: Icons.bluetooth),
        label(
          remote.error ??
              switch (phase) {
                'failed' || 'retrying' || 'waiting' => remote.status,
                'unsupported' =>
                  'Use a phone with Bluetooth Low Energy to control your player.',
                'preparing' ||
                'connecting' => 'Keep your player nearby with Bluetooth on.',
                'switching' => 'Waiting for your player to confirm.',
                'moved' => movedHelp,
                'bluetoothOff' => bluetoothHelp,
                _ =>
                  direct
                      ? 'Connect to $purpose. Music stays on your player.'
                      : 'Open Companion on your player, then set up Bluetooth here.',
              },
        ),
      ],
    );
  }

  Widget pairedActions(Widget left, Widget right) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.25) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, right],
        );
      }
      return Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      );
    },
  );

  Widget transport() {
    final playing = remote.authorized && remote.state['playing'] == true;
    final capability = playing ? 'canPause' : 'canPlay';
    final name = playing ? 'Pause' : 'Play';
    final change = perform(
      remote.action(capability),
      () => remote.command('SET_PLAYING', {'playing': !playing}, capability),
    );
    final icon = playing ? Icons.pause : Icons.play_arrow;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;
    Widget step(bool forward) {
      final cap = forward ? 'canNext' : 'canPrevious';
      final title = forward ? 'Next' : 'Previous';
      final glyph = forward ? Icons.skip_next : Icons.skip_previous;
      final callback = perform(
        remote.action(cap),
        () => remote.command(forward ? 'NEXT' : 'PREVIOUS', {}, cap),
      );
      return SizedBox.square(
        dimension: 56,
        child: apple
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: callback,
                child: Icon(glyph, size: 32, semanticLabel: title),
              )
            : IconButton(
                tooltip: title,
                onPressed: callback,
                icon: Icon(glyph, size: 32),
              ),
      );
    }

    return Padding(
      key: ValueKey((
        remote.scope,
        playing,
        remote.authorized,
        remote.state['title'],
      )),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          step(false),
          const SizedBox(width: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160, minHeight: 56),
              child: largeText
                  ? Semantics(
                      button: true,
                      enabled: change != null,
                      label: name,
                      onTap: change,
                      excludeSemantics: true,
                      child: SizedBox.square(
                        dimension: 64,
                        child: apple
                            ? CupertinoButton.filled(
                                padding: EdgeInsets.zero,
                                onPressed: change,
                                child: Icon(icon, size: 32),
                              )
                            : IconButton.filled(
                                tooltip: name,
                                onPressed: change,
                                icon: Icon(icon, size: 32),
                              ),
                      ),
                    )
                  : !remote.can(capability)
                  ? action(name, null, icon: icon)
                  : apple
                  ? CupertinoButton.filled(
                      onPressed: change,
                      padding: const EdgeInsets.all(12),
                      child: Icon(icon, size: 32, semanticLabel: name),
                    )
                  : FilledButton.icon(
                      onPressed: change,
                      icon: Icon(icon, size: 28),
                      label: Text(name, textAlign: TextAlign.center),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          step(true),
        ],
      ),
    );
  }

  Widget trackSummary(String title, String artist, String album) {
    final theme = Theme.of(context).textTheme;
    final art = remote.artwork;
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title.isEmpty ? 'No track connected' : title,
            style: theme.headlineSmall,
          ),
        ),
        if (artist.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(artist, style: theme.titleMedium),
        ],
        if (album.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            album,
            style: theme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    if (title.isEmpty || !remote.authorized) return details;
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact =
            bounds.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(16) > 22.4;
        final picture = SizedBox.square(
          dimension: compact ? 92 : 112,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(apple ? 8 : 12),
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: art == null
                  ? const Icon(Icons.music_note, size: 36)
                  : Image.memory(
                      art,
                      fit: BoxFit.contain,
                      semanticLabel: 'Album artwork',
                      errorBuilder: (context, error, stack) =>
                          const Icon(Icons.music_note, size: 36),
                    ),
            ),
          ),
        );
        return compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [picture, const SizedBox(height: 12), details],
              )
            : Row(
                children: [
                  picture,
                  const SizedBox(width: 16),
                  Expanded(child: details),
                ],
              );
      },
    );
  }

  List<Widget> player() {
    final title = textValue(remote.state['title']);
    final artist = textValue(remote.state['artist']);
    final album = textValue(remote.state['album']);
    final level = remote.volume['current'];
    final verified =
        remote.can('canAdjustVolume') && remote.volume['verified'] == true;
    if (!remote.authorized) {
      return [
        // First setup and explicit handoff can finish on Player. Stay here
        // when authorization arrives, without another tab change.
        if (!remote.hasSavedPlayer ||
            {
              'searching',
              'choosing',
              'permission',
              'approval',
              'busy',
            }.contains(remote.connectionPhase))
          ...setupView()
        else
          recovery('control playback'),
        if (remote.hasSavedPlayer && title.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Divider(),
          label('Last track · offline'),
          trackSummary(title, artist, album),
        ],
      ];
    }
    return [
      statusPanel(statusHeight),
      if (remote.state['accessError'] == 'NOTIFICATION_ACCESS_REQUIRED')
        label(
          'On DX340, enable playback session access in Notification access settings, then refresh the player.',
        ),
      const SizedBox(height: 14),
      trackSummary(title, artist, album),
      const SizedBox(height: 8),
      if (remote.progress.durationMs != null) ElapsedTime(remote: remote),
      transport(),
      if (remote.can('canSeek'))
        action(
          'Back 10 seconds',
          perform(remote.canSeekBackward, remote.seekBackward),
        ),
      const SizedBox(height: 8),
      const Divider(),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.volume_up_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Volume',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (level is int)
              Text(
                '$level',
                style: Theme.of(context).textTheme.titleLarge,
                semanticsLabel: 'Volume $level',
              ),
          ],
        ),
      ),
      if (verified) ...[
        if (textValue(remote.volume['outputLabel']).isNotEmpty)
          label(textValue(remote.volume['outputLabel'])),
        pairedActions(
          action(
            'Volume down',
            perform(
              remote.volumeStepAvailable(-1),
              () => remote.adjustVolume(-1),
            ),
            icon: apple ? null : Icons.volume_down,
          ),
          action(
            'Volume up',
            perform(
              remote.volumeStepAvailable(1),
              () => remote.adjustVolume(1),
            ),
            icon: apple ? null : Icons.volume_up,
          ),
        ),
        label(
          'Confirmed range ${remote.volume['verifiedMinimum']}–${remote.volume['verifiedMaximum']}. Recheck on DX340 after changing the output or gain.',
        ),
      ] else if (level is int)
        const Text(
          'Read only. Verify this output in Companion to enable adjustments.',
        )
      else
        Text(
          textValue(remote.volume['reason']).isNotEmpty
              ? textValue(remote.volume['reason'])
              : 'Volume is unavailable for this output.',
        ),
      if (remote.sources.isNotEmpty) ...[
        label('Music app', heading: true),
        for (final source in remote.sources)
          if (source['id'] == remote.state['source'])
            Semantics(
              selected: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        textValue(source['name']),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            action(
              '${textValue(source['name'])}${source['installed'] == false ? ' · unavailable' : ''}',
              perform(
                !remote.busy && source['installed'] != false,
                () => remote.command('SELECT_SOURCE', {'source': source['id']}),
              ),
              icon: Icons.music_note,
            ),
      ],
      const SizedBox(height: 12),
      action(
        'Refresh player',
        perform(true, () => remote.command('GET_STATE')),
        icon: Icons.refresh,
      ),
    ];
  }

  Widget libraryBrowseAction({bool compact = false, bool shortLabel = false}) {
    const title = 'Browse source library';
    final browse = perform(
      remote.can('canBrowse') && !remote.libraryLoading && !remote.busy,
      remote.root,
    );
    final folders = remote.offerLocalFolders;
    final scope = remote.scope;
    final choose = perform(
      folders && !remote.libraryLoading && !remote.busy,
      () => remote.localFolders(scope),
    );
    const open = 'Open local folders';
    Widget small(String name, IconData icon, VoidCallback? callback) =>
        SizedBox.square(
          key: ValueKey((name, scope)),
          dimension: 48,
          child: apple
              ? CupertinoButton(
                  onPressed: callback,
                  padding: EdgeInsets.zero,
                  child: Icon(icon, semanticLabel: name),
                )
              : IconButton(
                  tooltip: name,
                  onPressed: callback,
                  icon: Icon(icon),
                ),
        );

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          small(title, Icons.library_music, browse),
          if (folders) small(open, Icons.folder_open, choose),
        ],
      );
    }
    // Keep buttons named for screen readers even when the full visual
    // label would leave the list with only a fraction of a song visible.
    Widget labeled(
      String full,
      String short,
      IconData icon,
      VoidCallback? callback,
    ) {
      if (!shortLabel) return action(full, callback, icon: icon);
      return Semantics(
        label: full,
        button: true,
        enabled: callback != null,
        excludeSemantics: true,
        onTap: callback,
        child: action(short, callback, icon: icon),
      );
    }

    final root = labeled(title, 'Browse', Icons.library_music, browse);
    if (remote.state['source'] != 'com.ibasso.music' || remote.assisted) {
      return root;
    }
    // Reserve whichever toolbar is taller. A wrapped recovery label must
    // never push a different song under a finger. Keep actions separately keyed.
    return IndexedStack(
      index: folders ? 1 : 0,
      sizing: StackFit.passthrough,
      alignment: Alignment.center,
      children: [
        root,
        Row(
          key: ValueKey(('folders', scope)),
          children: [
            Expanded(
              child: labeled(open, 'Folders', Icons.folder_open, choose),
            ),
            const SizedBox(width: 8),
            small(title, Icons.library_music, browse),
          ],
        ),
      ],
    );
  }

  String? get browseHint {
    if (!remote.authorized || _tab.value != 1 || remote.libraryInvalidated) {
      return null;
    }
    if (!remote.can('canBrowse')) {
      return remote.browseExplanation.isNotEmpty
          ? remote.browseExplanation
          : 'Open the music app on your player, then refresh the player.';
    }
    if (remote.assisted) {
      return remote.assistedReady || remote.browseExplanation.isEmpty
          ? 'Keep the player awake and unlocked for assisted browsing.'
          : remote.browseExplanation;
    }
    return null;
  }

  bool get libraryUnavailable =>
      remote.authorized &&
      !remote.can('canBrowse') &&
      !remote.libraryLoading &&
      !remote.libraryInvalidated &&
      objects(remote.library['items']).isEmpty;

  List<Widget> library() {
    // There are no targets to keep still on an unsupported source. Give
    // the reason the full list width and let larger text flow vertically.
    if (libraryUnavailable) {
      final source = remote.sourceName;
      return [
        label(
          source.isEmpty
              ? 'Library unavailable'
              : '$source library unavailable',
          heading: true,
        ),
        Semantics(liveRegion: true, child: label(browseHint!)),
        if (remote.error case final error?) label(error),
        const SizedBox(height: 16),
        primaryAction('Back to Player', () => selectTab(0)),
      ];
    }
    return [
      if (!remote.authorized) recovery('browse music on DX340'),
      if (remote.libraryLoading)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: CircularProgressIndicator.adaptive(
              semanticsLabel: 'Loading library',
            ),
          ),
        ),
      if (remote.authorized &&
          remote.can('canBrowse') &&
          !remote.libraryLoading &&
          remote.library.isEmpty)
        label(
          remote.assisted
              ? 'Tap Browse source library to open the music app on your player.'
              : 'Tap Browse source library to see albums, artists and folders.',
        ),
      if (remote.canGoBack)
        action(
          'Back to parent',
          perform(
            remote.can('canBrowse') &&
                !remote.libraryLoading &&
                !remote.libraryInvalidated &&
                !remote.busy &&
                (!remote.assisted || remote.assistedReady),
            remote.back,
          ),
          icon: Icons.arrow_back,
        ),
      if (textValue(remote.library['title']).isNotEmpty)
        label(textValue(remote.library['title']), heading: true),
      for (final item in objects(remote.library['items']))
        musicRow(item, queue: false),
      if (remote.library.containsKey('items') &&
          objects(remote.library['items']).isEmpty &&
          !remote.libraryLoading)
        label('No items were returned for this page.'),
      if (!remote.assisted && remote.page > 0)
        action(
          'Previous page',
          perform(
            remote.can('canBrowse') &&
                !remote.libraryLoading &&
                !remote.libraryInvalidated &&
                !remote.busy,
            () => remote.more(remote.page - 1),
          ),
        ),
      if (remote.nextPage != null)
        action(
          remote.assisted ? 'Show more' : 'Next page',
          perform(
            remote.can('canBrowse') &&
                !remote.libraryLoading &&
                !remote.libraryInvalidated &&
                !remote.busy &&
                (!remote.assisted || remote.assistedReady),
            () => remote.more(remote.nextPage!),
          ),
        ),
    ];
  }

  Widget musicRow(Json item, {required bool queue}) {
    final queueRevision = remote.queueRevision;
    final libraryRevision = textValue(remote.library['revision']);
    final sourceScope = remote.scope;
    final assistedRoot =
        !queue &&
        item['uiAssisted'] == true &&
        {'mango-ui:root', 'mango-ui:playlists'}.contains(item['id']);
    final browsable = !queue && (item['browsable'] == true || assistedRoot);
    final enabled =
        !remote.busy &&
        (queue || !remote.libraryInvalidated) &&
        (queue ||
            (!(remote.assisted || item['uiAssisted'] == true) ||
                remote.assistedReady)) &&
        (!queue || !remote.queueLoading) &&
        (!assistedRoot || item['browsable'] == true) &&
        (browsable
            ? remote.can('canBrowse') && !remote.libraryLoading
            : remote.can(queue ? 'canPlayQueueItem' : 'canPlayItem') &&
                  (queue || item['playable'] == true));
    final callback = perform(
      enabled,
      () => queue
          ? remote.playQueue(item, revision: queueRevision)
          : browsable
          ? remote.open(
              item,
              revision: libraryRevision,
              sourceScope: sourceScope,
            )
          : remote.playItem(
              item,
              revision: libraryRevision,
              sourceScope: sourceScope,
            ),
    );
    final title = Text(
      textValue(item['title']).isEmpty ? 'Untitled' : textValue(item['title']),
    );
    final subtitle = assistedRoot
        ? remote.assistedReady
              ? item['browsable'] == true
                    ? 'Keep the player awake and unlocked'
                    : 'Refresh the library to check access'
              : remote.browseExplanation.isNotEmpty
              ? remote.browseExplanation
              : textValue(item['subtitle'])
        : textValue(item['subtitle']);
    final canSelect = queue
        ? remote.can('canPlayQueueItem')
        : remote.can('canPlayItem') && item['playable'] == true;
    final waiting = remote.waitingForRow(
      queue: queue,
      id: textValue(item['id']),
    );
    final icon = Icon(
      waiting
          ? Icons.hourglass_top
          : assistedRoot && !remote.assistedReady
          ? Icons.lock_outline
          : browsable
          ? Icons.folder_outlined
          : Icons.music_note,
      color: waiting
          ? apple
                ? _readableActionBlue.resolveFrom(context)
                : Theme.of(context).colorScheme.primary
          : null,
      semanticLabel: waiting
          ? 'Selection pending'
          : assistedRoot && !enabled
          ? 'Unavailable'
          : browsable
          ? 'Browse'
          : canSelect
          ? 'Play'
          : queue
          ? 'Queue track'
          : 'Unavailable',
    );
    final readOnly = queue && !canSelect && remote.authorized;
    final cupertinoRow = Row(
      children: [
        Icon(
          icon.icon,
          size: 22,
          color: icon.color,
          semanticLabel: icon.semanticLabel,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle(
                style: CupertinoTheme.of(context).textTheme.textStyle.copyWith(
                  color: readOnly || assistedRoot && !enabled
                      ? CupertinoColors.label.resolveFrom(context)
                      : enabled
                      ? _readableActionBlue.resolveFrom(context)
                      : CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
                child: title,
              ),
              if (subtitle.isNotEmpty)
                Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
        if (browsable)
          Visibility(
            visible: enabled,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: const CupertinoListTileChevron(),
          ),
      ],
    );
    return Column(
      key: ValueKey((
        queue,
        sourceScope,
        queue ? queueRevision : libraryRevision,
        item['id'],
      )),
      children: [
        if (apple)
          if (readOnly)
            Semantics(
              container: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: cupertinoRow,
              ),
            )
          else
            CupertinoButton(
              onPressed: callback,
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: cupertinoRow,
            )
        else
          ListTile(
            enabled: enabled || readOnly || assistedRoot && remote.authorized,
            contentPadding: EdgeInsets.zero,
            title: title,
            subtitle: subtitle.isEmpty ? null : Text(subtitle),
            leading: icon,
            trailing: browsable
                ? SizedBox.square(
                    dimension: 24,
                    child: enabled ? const Icon(Icons.chevron_right) : null,
                  )
                : null,
            onTap: callback,
            minVerticalPadding: 12,
          ),
        const Divider(height: 1),
      ],
    );
  }

  List<Widget> queueView() => [
    if (!remote.authorized) recovery('view the playback queue'),
    if (remote.authorized && !remote.can('canReadQueue'))
      label('This source has not exposed a usable queue.'),
    if (remote.authorized)
      action(
        'Refresh queue',
        perform(
          remote.can('canReadQueue') && !remote.queueLoading,
          () => remote.readQueue(),
        ),
        icon: Icons.refresh,
      ),
    if (remote.queueLoading) label('Loading queue…'),
    if (remote.authorized &&
        remote.can('canReadQueue') &&
        remote.queue.isEmpty &&
        !remote.queueLoading)
      label(
        remote.queueTotal == 0
            ? 'The queue is empty.'
            : 'Refresh to read the queue from DX340.',
      ),
    if (remote.queue.isNotEmpty && remote.queueTotal != null)
      label(
        'Queue items ${remote.queueOffset + 1}–${remote.queueOffset + remote.queue.length} of ${remote.queueTotal}',
      ),
    for (final item in remote.queue) musicRow(item, queue: true),
    if (remote.queueOffset > 0)
      action(
        'Start of queue',
        perform(
          remote.can('canReadQueue') && !remote.queueLoading,
          () => remote.readQueue(),
        ),
      ),
    if (remote.queueNextOffset != null)
      action(
        'Next queue page',
        perform(
          remote.can('canReadQueue') && !remote.queueLoading,
          () => remote.readQueue(remote.queueNextOffset!),
        ),
      ),
  ];
  Widget primaryAction(String title, VoidCallback? callback) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: apple
        ? CupertinoButton.filled(
            onPressed: callback,
            child: Text(title, textAlign: TextAlign.center),
          )
        : FilledButton(
            onPressed: callback,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(title, textAlign: TextAlign.center),
            ),
          ),
  );
  String deviceLabel(Json device) {
    final id = textValue(device['id']).replaceAll(RegExp(r'[:-]'), '');
    final name = textValue(device['name']).trim();
    final suffix = id.length <= 6 ? id : id.substring(id.length - 6);
    final duplicates = remote.devices.where(
      (entry) =>
          textValue(entry['name']).trim() == name &&
          textValue(
            entry['id'],
          ).replaceAll(RegExp(r'[:-]'), '').endsWith(suffix),
    );
    return 'Connect to ${name.isEmpty ? 'Player' : name} · ${duplicates.length > 1 ? id : suffix}';
  }

  String get bluetoothHelp => apple
      ? remote.resumeOnOpen
            ? 'Turn on Bluetooth in Settings. Remote will reconnect when you return.'
            : 'Turn on Bluetooth in Settings, then return here to connect.'
      : remote.resumeOnOpen
      ? 'Remote will reconnect when Bluetooth is on.'
      : 'Your phone needs Bluetooth to find nearby players.';
  static const movedHelp =
      'Music stays on your player. Connect again to switch control back.';

  List<Widget> setupView() {
    final phase = remote.connectionPhase;
    final waiting = remote.connectionInProgress;
    final heading = switch (phase) {
      'connected' => 'Connected to ${remote.savedPlayerName}',
      'searching' => 'Finding your player…',
      'connecting' => 'Connecting to your player…',
      'retrying' => 'Reconnecting to ${remote.savedPlayerName}…',
      'waiting' => 'Waiting for ${remote.savedPlayerName}',
      'preparing' => 'Preparing Bluetooth…',
      'approval' => 'Approve this phone on your player',
      'choosing' => 'Choose your player',
      'bluetoothOff' => 'Bluetooth is off',
      'unsupported' => 'Bluetooth unavailable',
      'permission' => apple ? 'Allow Bluetooth access' : 'Allow nearby devices',
      'busy' => 'Another controller is connected',
      'switching' => 'Switching control…',
      'moved' => 'Control moved to another device',
      'failed' => 'Connection needs another try',
      _ => 'Connect your player',
    };
    return [
      Semantics(liveRegion: true, child: label(heading, heading: true)),
      label(switch (phase) {
        'connected' =>
          remote.resumeOnOpen
              ? 'Press Back in Companion to leave phone control on. Open Remote to reconnect, even with the player screen off.'
              : 'Ready to control music. Audio stays on your player.',
        'searching' =>
          'Looking nearby for players running Companion. This takes about 10 seconds.',
        'connecting' =>
          remote.hasSavedPlayer && remote.resumeOnOpen
              ? 'Checking your saved connection. You can leave the player screen off.'
              : 'Keep Bluetooth and phone control on. Check for a pairing request on both devices.',
        'retrying' =>
          'Keep the player nearby. If phone control stopped, reopen Companion. Music commands won’t repeat.',
        'waiting' => remote.status,
        'unsupported' =>
          'Use a phone with Bluetooth Low Energy to control your player.',
        'preparing' => 'Allow the system permission request if it appears.',
        'approval' =>
          'In Companion, check Phone request and tap Approve. If it expired, reopen setup. Remote finishes automatically.',
        'choosing' =>
          'Select your player. The last characters identify devices with the same name.',
        'bluetoothOff' => bluetoothHelp,
        'permission' =>
          apple
              ? 'Bluetooth access connects directly to your player. Allow it in Settings, then tap Connect.'
              : remote.hasSavedPlayer
              ? 'Tap Connect and allow Nearby Devices access when prompted.'
              : 'Start phone setup in Companion on your player. Tap Connect here and allow Nearby Devices access.',
        'busy' => 'The other remote will disconnect. Music keeps playing.',
        'switching' => 'Waiting for your player to confirm.',
        'moved' => movedHelp,
        'failed' => remote.status,
        _ =>
          remote.hasSavedPlayer
              ? 'Keep Bluetooth on. Companion can run in the background.'
              : 'In Companion on your player, tap Set up first phone or Set up a new phone. Then connect here.',
      }),
      if (remote.error != null) label(remote.error!),
      if (phase == 'choosing' || phase == 'searching')
        for (final device in remote.devices)
          KeyedSubtree(
            key: ValueKey(device['id']),
            child: action(
              deviceLabel(device),
              perform(
                true,
                () => remote.selectDiscovered(textValue(device['id'])),
              ),
            ),
          ),
      if (waiting) ...[
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
        action('Cancel connection', perform(true, remote.cancelConnection)),
      ],
      if (remote.controlRequestAvailable) ...[
        primaryAction(
          'Take control on this phone',
          perform(remote.canRequestControl, remote.requestControl),
        ),
        action('Cancel connection', perform(true, remote.cancelConnection)),
      ],
      if (phase == 'choosing') ...[
        action(
          'Search again',
          perform(true, () => remote.connectPlayer(apple: apple, choose: true)),
        ),
        action('Cancel connection', perform(true, remote.cancelConnection)),
      ],
      if (!waiting &&
          !(phase == 'permission' && apple) &&
          !{
            'connected',
            'choosing',
            'busy',
            'bluetoothOff',
            'unsupported',
          }.contains(phase))
        primaryAction(
          connectLabel,
          perform(true, () => remote.connectPlayer(apple: apple)),
        ),
      if (phase == 'bluetoothOff' && !apple)
        primaryAction(
          'Turn on Bluetooth',
          perform(true, () => remote.invoke('enableBluetooth')),
        ),
      if (phase == 'permission')
        action(
          'Open app settings',
          perform(true, () => remote.invoke('appSettings')),
        ),
      if (phase == 'connected') ...[
        primaryAction('Open Player', () => setState(() => _tab.value = 0)),
        action('Disconnect', perform(true, remote.cancelConnection)),
        label('Disconnect stops automatic reconnection. Music keeps playing.'),
      ],
      if (!waiting && phase != 'busy') ...[
        if (remote.hasSavedPlayer &&
            {'failed', 'idle', 'moved'}.contains(phase))
          action(
            'Choose another player',
            perform(
              !remote.busy,
              () => remote.connectPlayer(apple: apple, choose: true),
            ),
            icon: Icons.search,
          ),
        action(
          _connectionHelp ? 'Hide connection help' : 'Connection help',
          () => setState(() => _connectionHelp = !_connectionHelp),
        ),
        if (_connectionHelp) ...[
          label(
            'For an approved phone, reopen Companion once if the player stopped it. Leave Bluetooth on. Only new phones need setup and approval.',
          ),
          if (phase == 'connected' || !remote.hasSavedPlayer && phase == 'idle')
            action(
              'Choose another player',
              perform(
                !remote.busy,
                () => remote.connectPlayer(apple: apple, choose: true),
              ),
            ),
          label(
            'For a new phone, open phone setup in Companion. Confirm matching Bluetooth codes, then approve the phone on the player. Optional assisted browsing needs the player awake and unlocked.',
          ),
          action(
            remote.exportingDiagnostics
                ? 'Preparing connection report…'
                : apple
                ? 'Share connection report'
                : 'Save connection report',
            perform(!remote.exportingDiagnostics, remote.exportDiagnostics),
            icon: apple ? CupertinoIcons.share : Icons.save_alt,
          ),
          label(
            'Includes recent connection states and request timings from this app session. Music titles, Bluetooth addresses and credentials are excluded.',
          ),
          if (remote.diagnosticsNotice != null)
            Semantics(
              liveRegion: true,
              child: label(remote.diagnosticsNotice!),
            ),
        ],
      ],
    ];
  }

  String? get readOnlyQueueHint {
    if (_tab.value != 2 ||
        !remote.can('canReadQueue') ||
        remote.can('canPlayQueueItem')) {
      return null;
    }
    return remote.can('canBrowse')
        ? 'Read-only queue. Choose tracks in Library.'
        : 'Read-only queue. Choose tracks on your player.';
  }

  String get pageMessage {
    if (!remote.authorized) return '';
    final name = remote.sourceName;
    final source = name.isEmpty ? 'Player' : name;
    final status = remote.status;
    final routine =
        status == 'Connected to player' ||
        status.startsWith('Library loaded.') ||
        status == 'Queue loaded.' ||
        status == 'Library changed. Browse again or refresh Queue.' ||
        status == 'Loading library…' ||
        status == 'Player state refreshed.' ||
        status == 'Playback state confirmed by source.';
    if (!routine) return status;
    if (_tab.value == 1) {
      if (remote.libraryInvalidated || browseHint != null) return '';
      if (remote.libraryLoading) return 'Loading $source…';
      return remote.assisted
          ? '$source · Assisted browsing'
          : '$source · Library';
    }
    if (_tab.value == 2) {
      return readOnlyQueueHint != null ? '' : '$source · Queue';
    }
    final playback = switch (remote.state['playbackState']) {
      2 => 'Paused',
      3 => 'Playing',
      6 => 'Buffering',
      1 => 'Stopped',
      _ => 'Connected',
    };
    return '$source · $playback';
  }

  Widget statusContent() {
    final compact = MediaQuery.textScalerOf(context).scale(16) > 28;
    final expired =
        _tab.value == 1 && remote.authorized && remote.libraryInvalidated;
    final message = pageMessage;
    // A failed selection may also expire its page. Preserve its specific
    // failure instead of replacing it with generic expiry instructions.
    final showRecovery =
        expired &&
        (message.isEmpty ||
            message == 'Playback request sent.' ||
            message == 'This page expired. Browse the library again.' ||
            message == 'Waiting for source…');
    // Keep one live announcement in the reserved space. Critical instructions
    // replace routine tips while the player is responding or needs attention.
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (remote.error case final error?)
            Text(
              error,
              style: TextStyle(
                color: apple
                    ? CupertinoColors.systemRed.resolveFrom(context)
                    : Theme.of(context).colorScheme.error,
              ),
            )
          else if (remote.busy)
            Text(compact ? 'Working…' : 'Waiting for the player…')
          else if (showRecovery)
            Text(compact ? 'Expired. Browse again.' : remote.libraryRecovery)
          else if (remote.assisted &&
              !remote.assistedReady &&
              browseHint != null)
            Text(browseHint!)
          else if (message.isNotEmpty)
            Text(message, style: Theme.of(context).textTheme.bodyMedium)
          else if (browseHint ?? readOnlyQueueHint case final hint?)
            Text(hint),
        ],
      ),
    );
  }

  double get statusHeight {
    final style = Theme.of(context).textTheme.bodyMedium!;
    return MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            (style.height ?? 1.5) *
            2 +
        16;
  }

  // Keep the target under a finger when a message wraps, the player locks,
  // or an operation starts. Long recovery instructions can scroll independently.
  Widget statusPanel(double height) => SizedBox(
    height: height,
    child: SingleChildScrollView(
      primary: false,
      key: ValueKey((
        remote.status,
        remote.error,
        remote.busy,
        remote.libraryInvalidated,
        readOnlyQueueHint,
        browseHint,
      )),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: statusContent(),
    ),
  );

  Widget stableBrowsingContent(Widget content) => LayoutBuilder(
    builder: (context, bounds) {
      if (!remote.authorized) return content;
      final libraryTab = _tab.value == 1;
      if (libraryTab && libraryUnavailable) {
        return Column(
          children: [
            Expanded(child: content),
            if (hasNowPlaying && bounds.maxHeight >= 320) browsingPlaybackBar(),
          ],
        );
      }
      final scaledBody = MediaQuery.textScalerOf(context).scale(16);
      final shortLabel = scaledBody > 28;
      final compact =
          bounds.maxHeight < 320 ||
          (bounds.maxHeight < 490 && scaledBody > 25.6) ||
          (bounds.maxWidth < 360 && scaledBody > 45);
      final height = statusHeight.clamp(0.0, bounds.maxHeight * 0.35);
      const toolbarKey = ValueKey('library-browse-toolbar');
      return Column(
        children: [
          if (compact)
            Padding(
              key: toolbarKey,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if (libraryTab) libraryBrowseAction(compact: true),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: statusPanel(height),
                    ),
                  ),
                  if (hasNowPlaying) playbackShortcut(),
                ],
              ),
            )
          else ...[
            if (libraryTab)
              Padding(
                key: toolbarKey,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 4,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: libraryBrowseAction(shortLabel: shortLabel),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: statusPanel(height),
            ),
          ],
          const Divider(height: 1),
          Expanded(child: content),
          if (!compact) browsingPlaybackBar(),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: remote,
    builder: (context, child) {
      final browsing = {1, 2}.contains(_tab.value);
      // A tab alone is not a browse location. Inheriting another folder's saved
      // offset can put a different song under a finger when a fast page arrives.
      final Object scrollContext = switch (_tab.value) {
        1 => (
          'library',
          remote.authorized,
          remote.scope,
          textValue(
            remote.library['viewRevision'] ?? remote.library['revision'],
          ),
          remote.currentParent,
          textValue(remote.library['viewParent'] ?? remote.library['parent']),
          remote.page,
          remote.libraryLoading,
          libraryUnavailable,
        ),
        2 => (
          'queue',
          remote.authorized,
          remote.scope,
          remote.queueRevision,
          remote.queueOffset,
        ),
        3 => ('setup', remote.connectionPhase),
        _ => ('tab', _tab.value, remote.authorized),
      };
      // Reset a deep scroll when an offer, permission prompt or retry replaces
      // the current screen. A reconnect must never hide its action offscreen.
      final position = remote.authorized || _tab.value == 3
          ? scrollContext
          : ('connection', _tab.value, remote.connectionPhase);
      final content = ListView(
        key: PageStorageKey(position),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          ...switch (_tab.value) {
            1 => library(),
            2 => queueView(),
            3 => setupView(),
            _ => player(),
          },
        ],
      );
      const icons = [
        Icons.play_circle_outline,
        Icons.library_music_outlined,
        Icons.queue_music,
        Icons.bluetooth,
      ];
      if (apple) {
        return CupertinoTheme(
          data: CupertinoThemeData(
            brightness: Theme.of(context).brightness,
            // Keep the same readable native action colors on every tab.
            primaryColor: _readableActionBlue,
            primaryContrastingColor: const CupertinoDynamicColor.withBrightness(
              color: CupertinoColors.white,
              darkColor: CupertinoColors.black,
            ),
          ),
          child: CupertinoPageScaffold(
            navigationBar: CupertinoNavigationBar(
              middle: Text(
                _tab.value == 0
                    ? (remote.hasSavedPlayer ? remote.savedPlayerName : 'DX340')
                    : _tabs[_tab.value],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: browsing
                          ? stableBrowsingContent(content)
                          : content,
                    ),
                  ),
                  // CupertinoTabScaffold normally supplies this chrome behavior;
                  // this shared shell composes the same fixed-height bar directly.
                  MediaQuery.withNoTextScaling(
                    child: CupertinoTabBar(
                      currentIndex: _tab.value,
                      onTap: selectTab,
                      items: [
                        for (var i = 0; i < 4; i++)
                          BottomNavigationBarItem(
                            icon: Icon(icons[i]),
                            label: _tabs[i],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _tab.value == 0
                ? (remote.hasSavedPlayer ? remote.savedPlayerName : 'DX340')
                : _tabs[_tab.value],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: browsing ? stableBrowsingContent(content) : content,
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab.value,
          onDestinationSelected: selectTab,
          destinations: [
            for (var i = 0; i < 4; i++)
              NavigationDestination(icon: Icon(icons[i]), label: _tabs[i]),
          ],
        ),
      );
    },
  );
}

/// Only this text rebuilds each second; hidden tabs and background apps do no work.
class ElapsedTime extends StatefulWidget {
  const ElapsedTime({super.key, required this.remote});
  final Remote remote;
  @override
  State<ElapsedTime> createState() => _ElapsedTimeState();
}

class _ElapsedTimeState extends State<ElapsedTime> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    widget.remote.addListener(_remoteChanged);
    _syncTimer();
  }

  @override
  void didUpdateWidget(ElapsedTime oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remote != widget.remote) {
      oldWidget.remote.removeListener(_remoteChanged);
      widget.remote.addListener(_remoteChanged);
    }
    _syncTimer();
  }

  void _remoteChanged() {
    // Lifecycle changes can disable frames before a parent rebuild occurs.
    // Cancel the timer immediately when the model freezes its estimate.
    _syncTimer();
    if (mounted) setState(() {});
  }

  void _syncTimer() {
    if (!widget.remote.progress.ticking) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        _syncTimer();
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    widget.remote.removeListener(_remoteChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.remote.progress;
    final kind = !widget.remote.authorized
        ? 'cached'
        : progress.needsRefresh
        ? 'refresh for current time'
        : progress.estimated
        ? 'estimated'
        : 'source snapshot';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        '${time(progress.positionMs)} / ${time(progress.durationMs)} · $kind',
        // A running clock should not interrupt screen-reader speech each second.
        semanticsLabel:
            'Elapsed ${time(progress.positionMs)} of ${time(progress.durationMs)}, $kind',
      ),
    );
  }
}

String time(dynamic value) {
  if (value is! num || !value.isFinite || value < 0) return '--:--';
  final seconds = value.toInt() ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
