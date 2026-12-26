import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'remote.dart';
import 'apple_library.dart';
import 'artwork_view.dart';
import 'ios_style.dart';
import 'elapsed_time.dart';
import 'lyrics_sheet.dart';
import 'playback_shortcut.dart';
import 'player_volume.dart';

export 'elapsed_time.dart' show ElapsedTime, time;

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
  final _appleList = AppleListController();
  bool _connectionHelp = false;
  bool _coverHelp = false;
  String _lyricsNotice = '';
  bool _managingLyrics = false;
  Remote get remote => widget.remote;
  bool get apple => Theme.of(context).platform == TargetPlatform.iOS;
  static const _tabs = ['Player', 'Library', 'Queue', 'Setup'];
  static const _readableActionBlue = PhoneInk.blue;
  PhoneInk get ink => PhoneInk(context);
  Widget group(
    List<Widget> children, {
    bool raised = false,
    double inset = 14,
  }) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    if (!apple) return body;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DecoratedBox(
        decoration: ink.surface(raised: raised),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: inset, vertical: 9),
          child: body,
        ),
      ),
    );
  }

  @override
  String get restorationId => 'phone_shell';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_tab, 'tab');
    remote.restoreTab(_tab.value);
  }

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
            if (mounted && index >= 0) {
              remote.restoreTab(index);
              setState(() => _tab.value = index);
            }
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
    _appleList.dispose();
    _tab.dispose();
    remote.dispose();
    super.dispose();
  }

  void setup() => selectTab(3);
  bool get hasNowPlaying =>
      remote.authorized && textValue(remote.state['title']).isNotEmpty;

  Widget playbackShortcut() => PlaybackShortcut(remote: remote, ios: apple);

  Widget browsingPlaybackBar() {
    final hasTrack = hasNowPlaying;
    final key = remote.lyricViewKey;
    final enoughRoom =
        MediaQuery.sizeOf(context).width >=
        (remote.deviceVolume == null ? 320 : 360);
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
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: apple
              ? TextStyle(
                  color: ink.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                )
              : null,
        ),
        if (MediaQuery.textScalerOf(context).scale(16) <= 22.4)
          Text(
            artist.isEmpty ? ' ' : artist,
            style: apple ? TextStyle(color: ink.secondary, fontSize: 14) : null,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
    void open() => selectTab(0);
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              onPressed: open,
              child: details,
            )
          : TextButton(
              onPressed: open,
              child: Align(alignment: Alignment.centerLeft, child: details),
            ),
    );
    final bar = DecoratedBox(
      key: const ValueKey('browsing-playback-bar'),
      decoration: apple
          ? ink.surface(raised: true, radius: 18)
          : BoxDecoration(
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
        padding: EdgeInsets.symmetric(horizontal: apple ? 9 : 16, vertical: 4),
        child: Row(
          children: [
            if (apple && remote.waitingForFolder)
              SizedBox.square(
                dimension: 40,
                child: Icon(CupertinoIcons.music_albums, color: ink.secondary),
              )
            else if (remote.appleLibrary || apple)
              Cover(remote.artwork, size: 40, seed: title.hashCode),
            Expanded(child: metadata),
            if (enoughRoom && hasTrack)
              IconButton(
                key: ValueKey(('browsing-lyrics', key)),
                tooltip: 'Current song lyrics',
                color: apple ? ink.accent : null,
                icon: Icon(
                  apple ? CupertinoIcons.text_quote : Icons.lyrics_outlined,
                ),
                onPressed: perform(
                  remote.canOpenLyrics,
                  () => showTrackLyrics(context, remote, key, apple),
                  transport: true,
                ),
              ),
            if (remote.deviceVolume != null) BrowsingVolumeButton(remote),
            const SizedBox(width: 8),
            if (hasTrack)
              apple
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: ink.tint,
                        shape: BoxShape.circle,
                      ),
                      child: playbackShortcut(),
                    )
                  : playbackShortcut()
            else
              const SizedBox.square(dimension: 48),
          ],
        ),
      ),
    );
    return apple
        ? Padding(padding: const EdgeInsets.fromLTRB(12, 5, 12, 4), child: bar)
        : bar;
  }

  Widget label(String text, {bool heading = false}) => Padding(
    padding: EdgeInsets.only(top: heading ? (apple ? 12 : 24) : 8, bottom: 8),
    child: Semantics(
      header: heading,
      child: Text(
        text,
        style: apple
            ? TextStyle(
                color: heading ? ink.text : ink.secondary,
                fontSize: heading ? 20 : 16,
                height: 1.32,
                letterSpacing: heading ? -.4 : -.1,
                fontWeight: heading ? FontWeight.w700 : FontWeight.w400,
              )
            : heading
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
            ? CupertinoButton(
                onPressed: onPressed,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                borderRadius: BorderRadius.circular(14),
                color: title == 'Disconnect' ? null : ink.tint,
                disabledColor: ink.line,
                foregroundColor: title == 'Disconnect'
                    ? ink.warning
                    : onPressed != null
                    ? ink.accent
                    : ink.secondary,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  child: child,
                ),
              )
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

  VoidCallback? perform(
    bool enabled,
    Future<dynamic> Function() callback, {
    bool playback = false,
    bool transport = false,
  }) {
    if (!enabled) return null;
    // A pointer can be released between a native event and the frame
    // that replaces this control. Check the captured gesture here too.
    final gesture = playback ? remote.playbackGesture : null;
    final track = transport ? remote.transportGesture : null;
    return () {
      if (track != null && !remote.currentTransport(track)) return;
      if (gesture != null && !identical(gesture, remote.playbackGesture)) {
        return;
      }
      unawaited(callback());
    };
  }

  // A Library or Queue tap can trigger a read. Bind it at pointer down,
  // even when the connection changed since the last frame was painted.
  final _tabPresses = <int, Object>{};
  Widget navigationBar(Widget child) => Listener(
    onPointerDown: (e) => _tabPresses[e.pointer] = remote.connectionGesture,
    onPointerCancel: (e) => _tabPresses.remove(e.pointer),
    // Flutter resolves the tap after dispatching the pointer-up event.
    onPointerUp: (e) => scheduleMicrotask(() => _tabPresses.remove(e.pointer)),
    child: child,
  );

  void tapTab(int tab) {
    if (_tabPresses.values.any(
      (link) => !identical(link, remote.connectionGesture),
    )) {
      return;
    }
    selectTab(tab);
  }

  void selectTab(int value) {
    if (_tab.value == value) {
      // A reconnected phone can already be on Library. Only a real tap
      // retries a missing/expired page. Leave an active list undisturbed.
      if (value == 2 && remote.queueChanged && !remote.updatingQueue) {
        unawaited(remote.enterTab(value));
      } else if (value == 1 &&
          (remote.appleLibrary || remote.directMusic) &&
          !remote.libraryLoading &&
          (remote.library.isEmpty || remote.libraryInvalidated)) {
        unawaited(remote.enterTab(value));
      }
      return;
    }
    setState(() => _tab.value = value);
    unawaited(remote.enterTab(value));
  }

  String get connectLabel => remote.hasSavedPlayer
      ? 'Connect to ${remote.savedPlayerName}'
      : 'Connect';

  // Native retries update one screen. Keep its gesture recognizer alive
  // and put changing status text below Cancel, even for long player names.
  String get _connectionScreen => switch (remote.connectionPhase) {
    'connecting' || 'retrying' || 'waiting' => 'connecting',
    final phase => phase,
  };

  Widget _endConnectionButton({bool compact = false}) {
    final screen = _connectionScreen;
    final gesture = remote.connectionGesture;
    void cancel() {
      if (screen == _connectionScreen &&
          identical(gesture, remote.connectionGesture)) {
        unawaited(remote.cancelConnection());
      }
    }

    return KeyedSubtree(
      key: ObjectKey(gesture),
      child: compact
          ? Tooltip(
              message: 'Cancel connection',
              excludeFromSemantics: true,
              child: SizedBox.square(
                dimension: 48,
                child: apple
                    ? CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: cancel,
                        child: const Icon(
                          CupertinoIcons.xmark,
                          semanticLabel: 'Cancel connection',
                        ),
                      )
                    : IconButton(
                        onPressed: cancel,
                        icon: const Icon(
                          Icons.close,
                          semanticLabel: 'Cancel connection',
                        ),
                      ),
              ),
            )
          : action(
              remote.authorized ? 'Disconnect' : 'Cancel connection',
              cancel,
            ),
    );
  }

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
    final waiting = remote.connectionInProgress;
    final heading = switch (_connectionScreen) {
      'bluetoothOff' => 'Bluetooth is off',
      'unsupported' => 'Bluetooth unavailable',
      'switching' => 'Switching control…',
      'moved' => 'Control moved to another device',
      'connecting' => 'Connecting…',
      'preparing' => 'Preparing Bluetooth…',
      'failed' => 'Connection interrupted',
      _ => direct ? 'Ready to reconnect' : 'Connect your player',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (apple) LinkIllustration(connected: false, waiting: waiting),
        Semantics(
          liveRegion: true,
          header: true,
          child: apple
              ? ConnectionTitle(heading)
              : Text(heading, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        if (waiting) ...[
          const LinearProgressIndicator(),
          _endConnectionButton(),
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
        if (phase == 'waiting') label('Waiting for ${remote.savedPlayerName}'),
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
        if (apple && (phase == 'unsupported' || phase == 'bluetoothOff'))
          action('Connection help', () {
            _connectionHelp = true;
            setup();
          }, icon: CupertinoIcons.question_circle),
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
    final name = playing
        ? 'Pause'
        : remote.caps['restartCurrent'] == true
        ? 'Restart'
        : 'Play';
    final change = perform(
      remote.action(capability),
      () => remote.command('SET_PLAYING', {'playing': !playing}, capability),
      playback: !playing,
      transport: true,
    );
    final icon = playing ? Icons.pause : Icons.play_arrow;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;
    final adjacent = remote.hasAdjacentControls;
    // Reserve the same three targets while switching from paused song
    // selection to normal playback. The labels can wrap within their slots.
    final centerWidth = largeText
        ? 64.0
        : apple
        ? 120.0
        : 144.0;
    // The list has 20 points of padding and each side has a 12-point gap.
    final stepWidth =
        ((MediaQuery.sizeOf(context).width - centerWidth - (apple ? 78 : 64)) /
                2)
            .clamp(56.0, 112.0);
    Widget step(bool forward) {
      final direction = forward ? 'next' : 'previous';
      final title = adjacent
          ? 'Play $direction song'
          : forward
          ? 'Next'
          : 'Previous';
      final glyph = forward ? Icons.skip_next : Icons.skip_previous;
      final callback = perform(
        remote.canStep(forward),
        () => remote.step(forward),
        playback: true,
        transport: true,
      );
      if (adjacent) {
        final scale = MediaQuery.textScalerOf(context);
        final name = !forward && stepWidth < scale.scale(54)
            ? 'prev'
            : direction;
        final split = stepWidth < scale.scale(83);
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(glyph, size: 28),
            Text(
              split ? 'Play\n$name' : 'Play $name',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        );
        return SizedBox(
          key: ValueKey((forward, remote.playbackGesture)),
          width: stepWidth,
          child: Semantics(
            button: true,
            enabled: callback != null,
            onTap: callback,
            excludeSemantics: true,
            label: title,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: apple
                  ? CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: callback,
                      child: content,
                    )
                  : TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: callback,
                      child: content,
                    ),
            ),
          ),
        );
      }
      return SizedBox(
        key: ValueKey((forward, remote.playbackGesture)),
        width: stepWidth,
        height: 56,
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
      key: ObjectKey(remote.transportGesture),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          step(false),
          const SizedBox(width: 12),
          Flexible(
            // Keep an in-progress Pause alive when the two skip buttons
            // receive new keys during a sink change.
            key: playing
                ? const ValueKey('pause')
                : ObjectKey(remote.playbackGesture),
            child: SizedBox(
              width: apple && !largeText && remote.can(capability)
                  ? 56
                  : centerWidth,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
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
                                  borderRadius: BorderRadius.circular(40),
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
                        borderRadius: BorderRadius.circular(40),
                        padding: const EdgeInsets.all(12),
                        child: Icon(icon, size: 32, semanticLabel: name),
                      )
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        onPressed: change,
                        icon: Icon(icon, size: 24),
                        label: Text(name, textAlign: TextAlign.center),
                      ),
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
    Widget details({bool abbreviated = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title.isEmpty ? 'No track connected' : title,
            style: apple
                ? TextStyle(
                    fontSize: abbreviated ? 22 : 24,
                    height: 1.16,
                    color: ink.text,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.55,
                  )
                : abbreviated
                ? theme.titleLarge
                : theme.headlineSmall,
            maxLines: abbreviated ? 2 : null,
            overflow: abbreviated ? TextOverflow.ellipsis : null,
          ),
        ),
        if (artist.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            artist,
            style: apple
                ? TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: ink.text,
                  )
                : theme.titleMedium,
            maxLines: abbreviated ? 1 : null,
            overflow: abbreviated ? TextOverflow.ellipsis : null,
          ),
        ],
        if (album.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            album,
            maxLines: abbreviated ? 1 : null,
            overflow: abbreviated ? TextOverflow.ellipsis : null,
            style: theme.bodyMedium?.copyWith(
              color: apple
                  ? ink.secondary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    if (title.isEmpty || !remote.authorized) return details();
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact =
            bounds.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(16) > 22.4;
        final picture = ArtworkView(
          remote: remote,
          ios: apple,
          size: compact ? 92 : 112,
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [picture, const SizedBox(height: 12), details()],
          );
        }
        // The title, artist and album can arrive in separate callbacks. Give
        // them a common footprint so a long name never displaces a shortcut.
        final identity = remote.songDetailsIdentity;
        void open() {
          if (identity != null) {
            unawaited(showSongDetails(context, remote, identity));
          }
        }

        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return Row(
          children: [
            picture,
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                button: true,
                label: [
                  title,
                  artist,
                  album,
                ].where((s) => s.isNotEmpty).join(', '),
                hint: 'Show song details',
                excludeSemantics: true,
                onTap: open,
                child: InkWell(
                  key: ValueKey(identity),
                  onTap: open,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: 112 * scale),
                    child: Row(
                      children: [
                        Expanded(child: details(abbreviated: true)),
                        const SizedBox(width: 4),
                        Icon(
                          apple ? CupertinoIcons.info : Icons.info_outline,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void showPlayerMessage(String title, String message) {
    showAdaptiveDialog<void>(
      context: context,
      builder: (context) {
        void close() => Navigator.pop(context);
        return AlertDialog.adaptive(
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            apple
                ? CupertinoDialogAction(
                    onPressed: close,
                    child: const Text('Done'),
                  )
                : TextButton(onPressed: close, child: const Text('Done')),
          ],
        );
      },
    );
  }

  void explainVolume() => showPlayerMessage(
    'Set up phone volume',
    'Playback works without volume setup. Drag the slider or tap − or + on Player. In Lyrics, tap the speaker.\n\n'
        'If you see Read only, open the selected music app on your player and pause any other music. Check that its output has adjustable volume.\n\n'
        'Companion → Phone volume shows the output and any optional limits. Older versions may require setting a range there.',
  );

  Widget readOnlyVolume() {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(apple ? CupertinoIcons.info : Icons.info_outline, size: 18),
        const SizedBox(width: 6),
        const Flexible(child: Text('Read only')),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      label: 'About read-only volume',
      onTap: explainVolume,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: apple
            ? CupertinoButton(
                onPressed: explainVolume,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: content,
              )
            : TextButton(onPressed: explainVolume, child: content),
      ),
    );
  }

  List<Widget> player() {
    final title = textValue(remote.state['title']);
    final artist = textValue(remote.state['artist']);
    final album = textValue(remote.state['album']);
    final key = remote.lyricViewKey;
    final lyrics = KeyedSubtree(
      key: ValueKey(key),
      child: action(
        'Lyrics',
        perform(
          remote.canOpenLyrics,
          () => showTrackLyrics(context, remote, key, apple),
          transport: true,
        ),
        icon: apple ? CupertinoIcons.text_quote : Icons.lyrics_outlined,
      ),
    );
    final level = remote.volume['current'];
    final verified =
        remote.can('canAdjustVolume') && remote.volume['verified'] == true;
    final volumeGesture = remote.volumeGesture;
    final inlineHelp =
        MediaQuery.sizeOf(context).width >= 370 &&
        MediaQuery.textScalerOf(context).scale(16) <= 18;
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
        if (remote.hasSavedPlayer &&
            title.trim().isNotEmpty &&
            title.trim() != 'No active track' &&
            !remote.currentAppUnavailable) ...[
          const SizedBox(height: 20),
          const Divider(),
          label('Last track · offline'),
          trackSummary(title, artist, album),
        ],
      ];
    }
    if (remote.currentAppUnavailable) {
      // Bluetooth can be ready before the selected music app is available.
      // A cached title, controls or output must not imply a working session.
      return [
        playerStatus(statusHeight),
        if (remote.availableSources.isNotEmpty)
          label('Choose a music app below to start controlling it.'),
        sourceControls(),
      ];
    }
    return [
      if (apple)
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: ink.tint,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(
                  remote.state['playing'] == true
                      ? CupertinoIcons.waveform
                      : CupertinoIcons.headphones,
                  color: ink.accent,
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: playerStatus(statusHeight - 4)),
          ],
        )
      else
        playerStatus(statusHeight),
      if (remote.state['accessError'] == 'NOTIFICATION_ACCESS_REQUIRED')
        label(
          'On your player, allow Companion in Notification access, then refresh.',
        ),
      SizedBox(height: apple ? 5 : 14),
      if (apple)
        group(
          [
            const SizedBox(height: 4),
            trackSummary(title, artist, album),
            if (remote.progress.durationMs != null) ElapsedTime(remote: remote),
            transport(),
          ],
          raised: true,
          inset: 12,
        )
      else ...[
        trackSummary(title, artist, album),
        const SizedBox(height: 8),
        if (remote.progress.durationMs != null) ElapsedTime(remote: remote),
        transport(),
      ],
      if (remote.caps['restartCurrent'] == true)
        label('Restart plays this song from the beginning.')
      else if (!remote.can('canPlay') &&
          remote.state['playing'] != true &&
          remote.hasLibraryChoices &&
          remote.can('canBrowse'))
        action('Choose a song', () => selectTab(1), icon: Icons.library_music),
      if (key.isNotEmpty)
        remote.can('canSeek') ? pairedActions(seekButton(), lyrics) : lyrics
      else if (remote.can('canSeek'))
        seekButton(),
      if (apple && remote.liveLyricKey.isNotEmpty)
        action(
          'Stop Live Lyrics',
          remote.stopLiveLyrics,
          icon: CupertinoIcons.lock_open,
        ),
      if (apple)
        const SizedBox(height: 10)
      else ...[
        const SizedBox(height: 8),
        const Divider(),
      ],
      ...volumeSection(
        verified: verified,
        level: level,
        inlineHelp: inlineHelp,
        volumeGesture: volumeGesture,
      ),
      if (remote.sources.isNotEmpty) sourceControls(),
    ];
  }

  List<Widget> volumeSection({
    required bool verified,
    required dynamic level,
    required bool inlineHelp,
    required Object volumeGesture,
  }) {
    final device = remote.deviceVolume;
    if (device != null) {
      final control = PlayerVolume(
        key: ObjectKey(volumeGesture),
        remote: remote,
        value: device,
        gesture: volumeGesture,
      );
      return [
        group([control]),
      ];
    }
    final values = <Widget>[
      ConstrainedBox(
        constraints: BoxConstraints(minHeight: apple ? 44 : 52),
        child: VolumeHeading(
          level: level is int ? level : null,
          color: apple ? ink.text : null,
          heading: verified && remote.canRefreshVolume
              ? 'Last volume'
              : verified && remote.checkingVolume
              ? 'Checking volume…'
              : 'Volume',
          help: !verified && level is int && inlineHelp
              ? readOnlyVolume()
              : null,
          leading: verified && remote.canRefreshVolume
              ? RefreshVolume(remote)
              : Icon(
                  apple
                      ? CupertinoIcons.speaker_2_fill
                      : Icons.volume_up_outlined,
                  color: apple ? ink.accent : null,
                ),
        ),
      ),
      if (verified) ...[
        if (textValue(remote.volume['outputLabel']).isNotEmpty)
          label(textValue(remote.volume['outputLabel'])),
        KeyedSubtree(
          key: ObjectKey(volumeGesture),
          child: pairedActions(
            action(
              'Volume down',
              perform(
                remote.volumeStepAvailable(-1),
                () => remote.adjustVolume(-1, gesture: volumeGesture),
              ),
              icon: apple ? null : Icons.volume_down,
            ),
            action(
              'Volume up',
              perform(
                remote.volumeStepAvailable(1),
                () => remote.adjustVolume(1, gesture: volumeGesture),
              ),
              icon: apple ? null : Icons.volume_up,
            ),
          ),
        ),
        label(
          'Confirmed range ${remote.volume['verifiedMinimum']}–${remote.volume['verifiedMaximum']}. Recheck on your player after changing the output or gain.',
        ),
      ] else if (level is int) ...[
        if (!inlineHelp)
          Align(alignment: Alignment.centerLeft, child: readOnlyVolume()),
      ] else
        Text(
          textValue(remote.volume['reason']).isNotEmpty
              ? textValue(remote.volume['reason'])
              : 'Volume is unavailable for this output.',
        ),
    ];
    if (!apple) return values;
    return [group(values)];
  }

  Widget sourceControls() => LayoutBuilder(
    builder: (context, constraints) {
      final gesture = remote.playbackGesture;
      final apps = remote.availableSources;
      if (apps.isEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('No supported music app is enabled.', heading: true),
            label(
              'Enable Mango Player or Apple Music on the player, then refresh.',
            ),
          ],
        );
      }
      final shortcuts = apps.any(
        (s) => remote.offersShortcut(textValue(s['id'])),
      );
      final columns =
          shortcuts &&
          constraints.maxWidth >=
              300 * MediaQuery.textScalerOf(context).scale(15) / 15;
      Widget app(Json source) {
        final id = textValue(source['id']);
        final name = textValue(source['name']);
        if (id == remote.state['source']) {
          return Semantics(
            selected: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 20,
                    color: apple
                        ? _readableActionBlue.resolveFrom(context)
                        : Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return action(
          name,
          perform(
            !remote.busy && remote.canChooseApp(id),
            () => remote.command('SELECT_SOURCE', {'source': id}),
            playback: true,
          ),
          icon: columns ? null : Icons.music_note,
        );
      }

      Widget shortcut(String id) {
        final local = id == Remote.mango;
        final enabled = remote.canNavigateLibrary && !remote.libraryLoading;
        void open() {
          if (remote.openFromPlayer(id, gesture)) {
            setState(() => _tab.value = 1);
          }
        }

        final ink = apple && enabled
            ? _readableActionBlue.resolveFrom(context)
            : null;
        final button = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              local ? Icons.folder_outlined : Icons.playlist_play,
              size: 21,
              color: ink,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                local ? 'Music folders' : 'Playlists',
                textAlign: TextAlign.center,
                style: TextStyle(color: ink),
              ),
            ),
          ],
        );
        const inset = EdgeInsets.symmetric(vertical: 12, horizontal: 8);
        return Semantics(
          button: true,
          enabled: enabled,
          label: local ? 'Music folders' : 'Playlists',
          hint: local
              ? 'Browse Music in internal storage'
              : 'Open downloaded playlists in Apple Music. May wake the player.',
          onTap: enabled ? open : null,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: apple
                ? CupertinoButton.tinted(
                    onPressed: enabled ? open : null,
                    padding: inset,
                    child: button,
                  )
                : FilledButton.tonal(
                    onPressed: enabled ? open : null,
                    style: FilledButton.styleFrom(padding: inset),
                    child: button,
                  ),
          ),
        );
      }

      Widget row(Json source) {
        final id = textValue(source['id']);
        final available = remote.offersShortcut(id);
        final choice = app(source);
        return KeyedSubtree(
          key: ValueKey((gesture, id, available)),
          child: columns
              ? ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Row(
                    children: [
                      Expanded(child: choice),
                      const SizedBox(width: 12),
                      Expanded(
                        child: available
                            ? shortcut(id)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    choice,
                    if (available) ...[shortcut(id), const SizedBox(height: 8)],
                  ],
                ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (columns)
            Row(
              children: [
                Expanded(child: label('Music app', heading: true)),
                const SizedBox(width: 12),
                Expanded(child: label('Browse', heading: true)),
              ],
            )
          else
            label('Music app', heading: true),
          for (final source in apps) row(source),
        ],
      );
    },
  );

  Widget seekButton() => KeyedSubtree(
    key: ValueKey((remote.transportGesture, remote.playbackGesture)),
    child: action(
      'Back 10 seconds',
      perform(
        remote.canSeekBackward,
        remote.seekBackward,
        playback: true,
        transport: true,
      ),
      icon: apple && MediaQuery.sizeOf(context).width >= 430
          ? CupertinoIcons.gobackward_10
          : null,
    ),
  );

  Widget libraryChoices({required bool compact, required bool shortLabel}) {
    final selected = remote.state['source'];
    final enabled = remote.canNavigateLibrary;
    final colors = Theme.of(context).colorScheme;
    final localName = remote.hasMusicFolder ? 'Music' : 'Mango';
    final mango = remote.hasLibrary(Remote.mango);
    final music = remote.hasLibrary(Remote.appleMusic);
    final categories = remote.hasMangoCategories;
    final direct = categories && !music;
    Widget choice(String id, String title, IconData icon, {bool more = false}) {
      final current =
          selected == id &&
          (!direct ||
              (more
                  ? !remote.musicPage && remote.library.isNotEmpty
                  : remote.musicPage || remote.library.isEmpty));
      final callback = perform(
        enabled &&
            (selected != id || remote.can('canBrowse')) &&
            (!more || !remote.libraryInvalidated),
        more ? remote.mangoCategories : () => remote.openLibrary(id),
        playback: true,
      );
      final foreground = apple
          ? (current
                ? _readableActionBlue.resolveFrom(context)
                : CupertinoColors.label.resolveFrom(context))
          : (current ? colors.onSecondaryContainer : colors.onSurfaceVariant);
      final fill = apple
          ? (current
                ? CupertinoColors.systemBackground.resolveFrom(context)
                : Colors.transparent)
          : (current ? colors.secondaryContainer : Colors.transparent);
      final child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: foreground),
          if (!compact && !shortLabel) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  color: foreground,
                  fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      );
      final radius = BorderRadius.circular(apple ? 9 : 26);
      final button = Semantics(
        key: ValueKey((remote.playbackGesture, id, more)),
        label: title,
        button: true,
        selected: current,
        enabled: callback != null,
        onTap: callback,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(color: fill, borderRadius: radius),
          child: apple
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: callback,
                  child: child,
                )
              : TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: callback,
                  child: child,
                ),
        ),
      );
      return compact
          ? SizedBox(width: 48, child: button)
          : Expanded(flex: id == Remote.appleMusic ? 6 : 5, child: button);
    }

    final choices = Container(
      height: 54,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: apple
            ? CupertinoColors.tertiarySystemFill.resolveFrom(context)
            : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(apple ? 12 : 30),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mango) choice(Remote.mango, localName, Icons.folder_outlined),
          if (music)
            choice(Remote.appleMusic, 'Apple Music', Icons.music_note_outlined),
          if (direct)
            choice(
              Remote.mango,
              'Mango categories',
              Icons.library_music_outlined,
              more: true,
            ),
        ],
      ),
    );
    if (compact) return choices;
    final more = perform(
      enabled && !remote.libraryInvalidated,
      remote.mangoCategories,
      playback: true,
    );
    return Row(
      children: [
        Expanded(child: choices),
        if (categories && !direct) ...[
          const SizedBox(width: 6),
          SizedBox.square(
            dimension: 48,
            child: apple
                ? CupertinoButton(
                    onPressed: more,
                    padding: EdgeInsets.zero,
                    child: const Icon(
                      CupertinoIcons.ellipsis_circle,
                      semanticLabel: 'Mango categories',
                    ),
                  )
                : IconButton(
                    onPressed: more,
                    tooltip: 'Mango categories',
                    icon: const Icon(Icons.more_horiz),
                  ),
          ),
        ],
      ],
    );
  }

  Widget libraryBrowseAction({bool compact = false, bool shortLabel = false}) {
    if (remote.hasLibraryChoices) {
      return libraryChoices(compact: compact, shortLabel: shortLabel);
    }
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
    if (remote.musicPage && !remote.currentMusicReady) {
      return remote.browseExplanation.isEmpty
          ? 'Enable Mango browsing on the player to play a file.'
          : remote.browseExplanation;
    }
    if (remote.assisted && remote.canWake && remote.assistedReady) {
      return remote.state['source'] == Remote.appleMusic
          ? 'Downloaded on your player'
          : 'Mango folders and playlists';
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

  List<Widget> libraryHeader() {
    if (remote.waitingForFolder) return [];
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
    final partial = remote.partialMusicFolder
        ? remote.musicFolderLocation
        : null;
    final empty = remote.sectionLocation;
    bool offerMusic() =>
        _tab.value == 1 &&
        remote.directMusic &&
        !remote.libraryLoading &&
        remote.library.isEmpty;
    return [
      if (!remote.authorized) recovery('browse music on your player'),
      if (partial != null)
        KeyedSubtree(
          key: ValueKey(partial),
          child: action(
            'Show entire folder',
            perform(
              remote.canNavigateLibrary,
              () => remote.reloadMusicFolder(partial),
            ),
            icon: Icons.folder_open_outlined,
          ),
        ),
      if (remote.libraryLoading && !remote.appending)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const CircularProgressIndicator.adaptive(
                semanticsLabel: 'Loading library',
              ),
              if (remote.appleLoadingLabel case final message?)
                Semantics(liveRegion: true, child: label(message)),
            ],
          ),
        ),
      if (offerMusic())
        KeyedSubtree(
          key: ValueKey(empty),
          child: primaryAction(
            'Open Music folders',
            perform(remote.canNavigateLibrary, () async {
              if (identical(empty, remote.sectionLocation) && offerMusic()) {
                await remote.enterTab(1);
              }
            }),
          ),
        )
      else if (remote.authorized &&
          remote.can('canBrowse') &&
          !remote.libraryLoading &&
          remote.library.isEmpty &&
          (!remote.appleLibrary ||
              (pageMessage.isEmpty && remote.error == null)))
        label(
          remote.assisted
              ? remote.hasLibraryChoices
                    ? remote.appleLibrary
                          ? 'Open a downloaded section above. Apple Music starts with Playlists.'
                          : 'Tap Apple Music to open Downloaded on the player.'
                    : 'Tap Browse source library to open the music app on your player.'
              : remote.hasLibraryChoices
              ? 'Choose a library above.'
              : 'Tap Browse source library to see albums, artists and folders.',
        ),
      if (remote.canGoBack && !remote.showingRun)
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
      if (!remote.showingRun && textValue(remote.library['title']).isNotEmpty)
        label(textValue(remote.library['title']), heading: true),
    ];
  }

  List<Widget> libraryFooter() {
    if (libraryUnavailable) return [];
    if (remote.showingRun) {
      return [
        if (remote.libraryRows.isEmpty)
          label(
            remote.songQuery.isNotEmpty
                ? 'No downloaded songs found.'
                : 'This folder is empty.',
          ),
        if (remote.appending || remote.listHasMore)
          pageIndicator(remote.appending)
        else if (remote.waitingForMore)
          const SizedBox(height: 54),
      ];
    }
    return [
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

  Widget musicRow(Json item, {required bool queue, required int index}) {
    final run = queue ? null : remote.listIdentity;
    final continuous = !queue && remote.showingRun;
    final queueRevision = remote.queueRevision;
    final queueGesture = queue ? remote.queueGesture : null;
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
            ? remote.can('canBrowse') &&
                  (!remote.libraryLoading || remote.appending)
            : queue
            ? remote.canSelectQueueRow(index)
            : remote.can('canPlayItem') &&
                  remote.currentMusicReady &&
                  item['playable'] == true);
    final callback = perform(
      enabled,
      () => queue
          ? remote.playQueue(
              item,
              revision: queueRevision,
              gesture: queueGesture,
            )
          : run != null
          ? remote.activateRow(run, index, item)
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
      playback: !browsable,
    );
    final title = Text(
      textValue(item['title']).isEmpty ? 'Untitled' : textValue(item['title']),
      style: !apple && !queue && remote.waitingForFolder
          ? TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)
          : null,
    );
    final routineLocal =
        !queue &&
        remote.musicPage &&
        ((item['browsable'] == true && item['subtitle'] == 'Folder') ||
            (item['playable'] == true && item['subtitle'] == 'Mango Player'));
    final subtitle = routineLocal
        ? ''
        : assistedRoot
        ? remote.assistedReady
              ? item['browsable'] == true
                    ? remote.canWake
                          ? 'Opens in Mango'
                          : 'Keep the player awake and unlocked'
                    : 'Refresh the library to check access'
              : remote.browseExplanation.isNotEmpty
              ? remote.browseExplanation
              : textValue(item['subtitle'])
        : textValue(item['subtitle']);
    final canSelect = queue
        ? remote.canSelectQueueRow(index)
        : remote.currentMusicReady &&
              remote.can('canPlayItem') &&
              item['playable'] == true;
    final waiting = run != null
        ? remote.rowPending(index)
        : remote.waitingForRow(queue: queue, id: textValue(item['id']));
    final localLyrics =
        !queue &&
        remote.musicPage &&
        remote.musicLyrics &&
        item['musicLyricsFile'] == true &&
        item['playable'] == true &&
        !browsable;
    final icon = Icon(
      waiting
          ? Icons.hourglass_top
          : assistedRoot && !remote.assistedReady
          ? Icons.lock_outline
          : browsable
          ? Icons.folder_outlined
          : localLyrics
          ? Icons.lyrics_outlined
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
          ? localLyrics
                ? 'Play, local lyrics file available'
                : 'Play'
          : queue
          ? 'Queue track'
          : 'Unavailable',
    );
    final readOnly = queue && !canSelect && remote.authorized;
    // Queue IDs can repeat across lists, and different recordings can
    // have the same title. Show the position even for read-only rows.
    final mango =
        remote.state['source'] == Remote.mango &&
        item.containsKey('mangoPlayable');
    final numbered =
        queue &&
        (mango ||
            remote.state['source'] == Remote.appleMusic &&
                remote.state.containsKey('appleQueueRevision'));
    final ordinal = remote.queueOffset + index + 1;
    final current =
        numbered &&
        !waiting &&
        (mango
            ? remote.isCurrentMangoRow(index)
            : remote.isCurrentAppleRow(index));
    final playing = remote.state['playing'] == true;
    Widget leading({required bool ios}) {
      if (!numbered) {
        return ios
            ? Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ink.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  waiting || assistedRoot && !remote.assistedReady
                      ? icon.icon
                      : browsable
                      ? CupertinoIcons.folder_fill
                      : localLyrics
                      ? CupertinoIcons.text_quote
                      : CupertinoIcons.music_note,
                  size: 19,
                  color: enabled || readOnly ? ink.accent : ink.secondary,
                  semanticLabel: icon.semanticLabel,
                ),
              )
            : icon;
      }
      final color = readOnly
          ? ios
                ? CupertinoColors.secondaryLabel.resolveFrom(context)
                : Theme.of(context).colorScheme.onSurfaceVariant
          : ios
          ? _readableActionBlue.resolveFrom(context)
          : Theme.of(context).colorScheme.primary;
      final label = waiting
          ? 'Selection pending, track $ordinal'
          : canSelect
          ? 'Play queue track $ordinal'
          : 'Queue track $ordinal, read only';
      return Semantics(
        label: current
            ? '$label, current song ${playing ? 'playing' : 'paused'}'
            : label,
        excludeSemantics: true,
        child: SizedBox(
          width: 48,
          height: 36,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: current ? color.withValues(alpha: 0.11) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: waiting
                  ? icon
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (current) ...[
                            Icon(
                              playing ? Icons.graphic_eq : Icons.pause_rounded,
                              color: color,
                              size: 16,
                            ),
                            const SizedBox(width: 2),
                          ],
                          Text(
                            '$ordinal',
                            maxLines: 1,
                            style: Theme.of(
                              context,
                            ).textTheme.titleSmall?.copyWith(color: color),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    final cupertinoRow = Row(
      children: [
        leading(ios: true),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle(
                style: CupertinoTheme.of(context).textTheme.textStyle.copyWith(
                  color: current || waiting
                      ? ink.accent
                      : enabled || readOnly || assistedRoot
                      ? ink.text
                      : ink.secondary,
                  fontWeight: FontWeight.w500,
                  fontSize: 16,
                ),
                child: title,
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 14, color: ink.secondary),
                ),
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
          )
        else
          // Always reserve the trailing space, including during a pending tap.
          // At large text a few extra points can remove a whole wrapped line.
          SizedBox(
            width: 20,
            child: canSelect && !waiting && !current
                ? ExcludeSemantics(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Icon(
                        CupertinoIcons.play_fill,
                        color: enabled ? ink.accent : ink.secondary,
                        size: 14,
                      ),
                    ),
                  )
                : null,
          ),
      ],
    );
    return Column(
      key: ValueKey((
        queue,
        sourceScope,
        queue ? queueRevision : run ?? libraryRevision,
        queueGesture,
        browsable ? null : remote.playbackGesture,
        item['id'],
        index,
      )),
      children: [
        if (apple)
          if (readOnly)
            Semantics(
              container: true,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: continuous ? 12 : 16),
                child: cupertinoRow,
              ),
            )
          else
            CupertinoButton(
              onPressed: callback,
              padding: EdgeInsets.symmetric(vertical: continuous ? 12 : 16),
              child: cupertinoRow,
            )
        else
          ListTile(
            enabled: enabled || readOnly || assistedRoot && remote.authorized,
            contentPadding: EdgeInsets.zero,
            title: title,
            subtitle: subtitle.isEmpty ? null : Text(subtitle),
            leading: leading(ios: false),
            trailing: browsable
                ? SizedBox.square(
                    dimension: 24,
                    child: enabled ? const Icon(Icons.chevron_right) : null,
                  )
                : null,
            onTap: callback,
            minVerticalPadding: continuous ? 8 : 12,
            minTileHeight: continuous ? (subtitle.isEmpty ? 52 : 64) : null,
          ),
        const Divider(height: 1),
      ],
    );
  }

  Widget queueRange() {
    final range = label(
      'Queue items ${remote.queueOffset + 1}–${remote.queueOffset + remote.queue.length} of ${remote.queueTotal}',
    );
    final updating = remote.updatingQueue && !remote.appendingQueue;
    if (!updating && !remote.queueChanged) return range;
    // A large-text count can occupy more than one line. Reserve its height
    // until fresh items arrive so the old rows can't slide under a finger.
    return Stack(
      children: [
        Visibility(
          visible: false,
          maintainSize: true,
          maintainState: true,
          maintainAnimation: true,
          child: range,
        ),
        label(updating ? 'Updating queue…' : 'Queue changed.'),
      ],
    );
  }

  List<Widget> queueHeader() => [
    if (!remote.authorized) recovery('view the playback queue'),
    if (remote.authorized && !remote.can('canReadQueue'))
      label('This source has not exposed a usable queue.'),
    if (remote.authorized && remote.queue.isEmpty)
      action(
        'Refresh queue',
        perform(
          remote.can('canReadQueue') && !remote.queueLoading,
          () => remote.readQueue(),
        ),
        icon: Icons.refresh,
      ),
    if (remote.queueLoading && !remote.appendingQueue && remote.queue.isEmpty)
      label('Loading queue…'),
    if (remote.authorized &&
        remote.can('canReadQueue') &&
        remote.queue.isEmpty &&
        !remote.queueLoading)
      label(
        remote.queueChanged
            ? (remote.updatingQueue ? 'Updating queue…' : 'Queue changed.')
            : remote.queueTotal == 0
            ? 'The queue is empty.'
            : 'Refresh to read the queue from your player.',
      ),
    if (remote.queue.isNotEmpty && remote.queueTotal != null) queueRange(),
  ];

  List<Widget> queueFooter() => [
    if (!remote.queueChanged &&
        remote.can('continuousQueue') &&
        remote.queueOffset == 0 &&
        (remote.appendingQueue || remote.queueNextOffset != null))
      pageIndicator(remote.appendingQueue),
    if (remote.queueOffset > 0)
      action(
        'Start of queue',
        perform(
          remote.can('canReadQueue') && !remote.queueLoading,
          () => remote.readQueue(),
        ),
      ),
    if (!remote.queueChanged &&
        remote.queueNextOffset != null &&
        (!remote.can('continuousQueue') || remote.queueOffset > 0))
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            borderRadius: BorderRadius.circular(16),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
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

  Future<void> _manageLyrics() async {
    final store = remote.savedLyrics;
    if (store == null || _managingLyrics) return;
    _managingLyrics = true;
    try {
      final count = await store.count();
      if (!mounted || _tab.value != 3) return;
      final clear = await showAdaptiveDialog<bool>(
        context: context,
        builder: (context) {
          Widget choice(String text, bool remove) {
            void choose() => Navigator.pop(context, remove);
            return apple
                ? CupertinoDialogAction(
                    onPressed: choose,
                    isDestructiveAction: remove,
                    child: Text(text),
                  )
                : TextButton(onPressed: choose, child: Text(text));
          }

          return AlertDialog.adaptive(
            scrollable: true,
            title: const Text('Offline lyrics'),
            content: Text(
              count < 0
                  ? 'Couldn’t access saved lyrics on this phone.'
                  : count == 0
                  ? 'No songs saved on this phone.'
                  : '$count of 200 songs saved on this phone. You can remove one copy from Lyrics options while viewing that song. Clearing all removes every offline lyric copy on this phone. Music and downloads on the player stay untouched.',
            ),
            actions: [
              choice('Done', false),
              if (count > 0) choice('Clear all lyrics', true),
            ],
          );
        },
      );
      if (clear != true || !mounted) return;
      final ok = await store.clear();
      if (mounted) {
        setState(
          () => _lyricsNotice = ok
              ? 'Saved lyrics cleared.'
              : 'Couldn’t clear all lyrics. Try again.',
        );
      }
    } finally {
      _managingLyrics = false;
    }
  }

  Future<void> _confirmClearCovers() async {
    final clear = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) {
        Widget choice(String title, bool remove) {
          void select() => Navigator.pop(context, remove);
          return apple
              ? CupertinoDialogAction(
                  onPressed: select,
                  isDestructiveAction: remove,
                  child: Text(title),
                )
              : TextButton(onPressed: select, child: Text(title));
        }

        return AlertDialog.adaptive(
          title: const Text('Clear cover previews?'),
          content: const Text(
            'This removes library previews for all players from this phone. Your music and downloads stay on the player.',
          ),
          actions: [choice('Cancel', false), choice('Clear', true)],
        );
      },
    );
    if (clear == true && mounted) await remote.clearCovers();
  }

  List<Widget> setupView() {
    final phase = remote.connectionPhase;
    final waiting = remote.connectionInProgress;
    final connecting = _connectionScreen == 'connecting';
    final heading = switch (_connectionScreen) {
      'connected' => 'Connected to ${remote.savedPlayerName}',
      'searching' => 'Finding your player…',
      'connecting' => 'Connecting to your player…',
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
    final detail = label(switch (phase) {
      'connected' =>
        remote.resumeOnOpen
            ? 'Press Back in Companion to leave phone control on. Open Remote to reconnect, even with the player screen off.'
            : 'Ready to control music. Audio stays on your player.',
      'searching' =>
        'Looking nearby for players running Companion. This takes about 10 seconds.',
      'connecting' =>
        remote.hasSavedPlayer && remote.resumeOnOpen
            ? 'Checking your saved connection. You can leave the player screen off.'
            : apple
            ? 'Check the pairing prompt on your iPhone. Swipe down on the player for a Bluetooth request. Confirm only matching codes.'
            : 'Swipe down on both devices for the Bluetooth pairing request. Confirm only matching codes.',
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
    });
    final introduction = <Widget>[
      Semantics(
        liveRegion: true,
        header: true,
        child: apple ? ConnectionTitle(heading) : label(heading, heading: true),
      ),
      if (!connecting) detail,
    ];
    return [
      if (apple) ...[
        LinkIllustration(connected: phase == 'connected', waiting: waiting),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: introduction,
        ),
      ] else
        ...introduction,
      if (!connecting && remote.error != null) label(remote.error!),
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
        _endConnectionButton(),
      ],
      if (connecting) ...[
        if (phase == 'waiting') label('Waiting for ${remote.savedPlayerName}'),
        detail,
        if (remote.error != null) label(remote.error!),
      ],
      if (remote.controlRequestAvailable) ...[
        primaryAction(
          'Take control on this phone',
          perform(remote.canRequestControl, remote.requestControl),
        ),
        _endConnectionButton(),
      ],
      if (phase == 'choosing') ...[
        action(
          'Search again',
          perform(true, () => remote.connectPlayer(apple: apple, choose: true)),
        ),
        _endConnectionButton(),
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
        primaryAction('Open Player', () => selectTab(0)),
        if (apple) const SizedBox(height: 8),
        _endConnectionButton(),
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
          icon: apple ? CupertinoIcons.question_circle : null,
        ),
        if (_connectionHelp) ...[
          if (remote.remoteRelease case final release?) label(release),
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
            'New phone? Open setup in Companion. Swipe down on Android for pairing. Match the codes, then approve in Companion.',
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
          label(
            'To browse from sleep, enable “Let the phone wake this player for music” in Companion. A secure lock still needs unlocking.',
          ),
        ],
        if (_tab.value == 3 &&
            remote.authorized &&
            remote.volume['current'] is int &&
            remote.deviceVolume == null &&
            remote.volume['verified'] != true)
          action(
            'Set up phone volume',
            explainVolume,
            icon: apple ? CupertinoIcons.speaker_2 : Icons.volume_up_outlined,
          ),
        if (remote.covers.length > 0 ||
            remote.coverNotice != null ||
            remote.can('canReadCovers')) ...[
          label('Apple Music covers', heading: true),
          label(remote.savedCovers),
          if (remote.temporaryCovers)
            label(
              'Some previews are only available until you close the app. Browse them again after freeing up space.',
            ),
          if (remote.coverNotice case final notice?)
            Semantics(liveRegion: true, child: label(notice)),
          action(
            _coverHelp ? 'Hide cover options' : 'Cover options',
            () => setState(() => _coverHelp = !_coverHelp),
            icon: _coverHelp ? Icons.expand_less : Icons.expand_more,
          ),
          if (_coverHelp) ...[
            label(
              'Browse Apple Music over Bluetooth to save covers for offline use. Open an album or playlist to fill a missing cover.',
            ),
            label(
              'Remote keeps up to 512 different previews. Repeated covers can appear in several lists. For blank tiles, use Find missing covers in Playlists or Songs. Turn off previews in Companion to stop saving new ones.',
            ),
            action(
              'Clear saved covers',
              perform(remote.covers.length > 0, _confirmClearCovers),
              icon: Icons.delete_outline,
            ),
          ],
        ],
        if (_tab.value == 3 && remote.savedLyrics != null) ...[
          label('Offline lyrics', heading: true),
          label(
            'Open Lyrics to read a matching .lrc file from Music or save a copy on this phone. Only Find online needs internet.',
          ),
          action(
            'Manage saved lyrics',
            _manageLyrics,
            icon: apple ? CupertinoIcons.text_quote : Icons.lyrics_outlined,
          ),
          if (_lyricsNotice.isNotEmpty)
            Semantics(liveRegion: true, child: label(_lyricsNotice)),
        ],
      ],
    ];
  }

  String? get readOnlyQueueHint {
    if (_tab.value != 2 ||
        remote.queueChanged ||
        !remote.can('canReadQueue') ||
        remote.hasQueueActions) {
      return null;
    }
    return remote.can('canBrowse')
        ? 'Read-only queue. Choose tracks in Library.'
        : 'Read-only queue. Choose tracks on your player.';
  }

  String get pageMessage {
    if (remote.waitingForFolder) {
      if (MediaQuery.textScalerOf(context).scale(16) > 28) {
        return 'Keep Bluetooth on';
      }
      return remote.connectionPhase == 'waiting' && remote.status.isNotEmpty
          ? remote.status
          : 'Choose a song once your player reconnects.';
    }
    if (!remote.authorized) return '';
    final name = remote.sourceName;
    final source = name.isEmpty ? 'Player' : name;
    if (!remote.routineStatus) return remote.status;
    if (remote.currentAppUnavailable) return 'Player connected';
    if (_tab.value == 1) {
      if (remote.libraryInvalidated || browseHint != null) return '';
      if (remote.appending) return 'Loading more…';
      if (remote.libraryLoading) return 'Loading $source…';
      if (remote.searchingFolder) {
        final name = textValue(remote.library['title']);
        if (name.isNotEmpty && name != 'Music') return 'Searching in $name';
      }
      if (remote.musicPage || remote.directMusic && remote.library.isEmpty) {
        if (MediaQuery.textScalerOf(context).scale(16) > 28) return 'Music';
        if (remote.partialMusicFolder) return 'Showing part of this folder';
        return 'Internal storage · Music';
      }
      if (remote.appleLibrary) return '';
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

  String _browsingMessage({bool compact = false}) {
    if (remote.error case final error?) return error;
    if (_tab.value == 1 && remote.locating) return remote.selectionProgress;
    if (_tab.value == 1 && remote.listIssue != null) return remote.listIssue!;
    if (remote.busy) return compact ? 'Working…' : 'Waiting for the player…';
    final expired =
        _tab.value == 1 && remote.authorized && remote.libraryInvalidated;
    final message = pageMessage;
    // A failed selection may also expire its page. Preserve its specific
    // failure instead of replacing it with generic expiry instructions.
    final showRecovery =
        expired &&
        (message.isEmpty ||
            message == 'Playback request sent.' ||
            message == _pageExpired ||
            message == 'Waiting for source…');
    if (showRecovery) {
      return compact ? 'Expired. Browse again.' : remote.libraryRecovery;
    }
    if (remote.assisted && !remote.assistedReady && browseHint != null) {
      return browseHint!;
    }
    return message.isNotEmpty
        ? message
        : (browseHint ?? readOnlyQueueHint ?? '');
  }

  Widget statusContent() {
    final compact = MediaQuery.textScalerOf(context).scale(16) > 28;
    final message = _browsingMessage(compact: compact);
    // Only one live announcement in the reserved space.
    return Semantics(
      liveRegion: true,
      child: message.isEmpty
          ? const SizedBox.shrink()
          : Text(
              message,
              style: remote.error == null
                  ? null
                  : TextStyle(
                      color: apple
                          ? ink.warning
                          : Theme.of(context).colorScheme.error,
                    ),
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

  // Player is already a scrollable page. A second vertical scroller here can
  // trap swipes in landscape, particularly at accessibility text sizes.
  Widget playerStatus(double height) {
    final compact = MediaQuery.textScalerOf(context).scale(16) > 28;
    final message =
        remote.error ??
        (remote.busy
            ? (compact ? 'Working…' : 'Waiting for the player…')
            : pageMessage);
    return _readableStatus(height, 'Player', message);
  }

  Widget _readableStatus(double height, String page, String message) {
    final errorColor = apple
        ? ink.warning
        : Theme.of(context).colorScheme.error;
    final style = Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: remote.error == null ? (apple ? ink.text : null) : errorColor,
    );
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final measure = TextPainter(
            text: TextSpan(text: message, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
          )..layout(maxWidth: bounds.maxWidth);
          final more = measure.didExceedMaxLines || measure.height > height;
          final iconOnly =
              page == 'Library' &&
              (measure.preferredLineHeight > height ||
                  bounds.maxWidth < measure.preferredLineHeight * 4 + 30);
          measure.dispose();
          final text = Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: style,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          );
          if (!more) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: text,
            );
          }
          final icon = Icon(
            apple ? CupertinoIcons.info : Icons.info_outline,
            size: 22,
            color: iconOnly
                ? (apple ? ink.accent : Theme.of(context).colorScheme.primary)
                : null,
          );
          return Tooltip(
            message: 'Read ${page.toLowerCase()} status',
            child: InkWell(
              onTap: () => showPlayerMessage('$page status', message),
              child: iconOnly
                  ? Semantics(
                      liveRegion: true,
                      label: message,
                      button: true,
                      child: Center(child: icon),
                    )
                  : Row(
                      children: [
                        Expanded(child: text),
                        const SizedBox(width: 8),
                        icon,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }

  // Browsing status is outside the music list and can scroll independently.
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
      padding: EdgeInsets.symmetric(vertical: height <= 48 ? 3 : 8),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodyMedium,
        child: statusContent(),
      ),
    ),
  );

  Widget pageIndicator(bool loading) => SizedBox(
    height: 54,
    child: Center(
      child: loading
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator.adaptive(
                semanticsLabel: 'Loading more',
              ),
            )
          : const Icon(
              Icons.keyboard_arrow_down,
              semanticLabel: 'Scroll for more',
            ),
    ),
  );

  // Observe only the music list, never the independently scrolling status area.
  // After a deliberate browse, fill a short viewport. Beyond that read one
  // segment at a time as the user nears the end. No timer polls the player.
  bool _nearEndScheduled = false;
  bool _continuedFilter = false;

  // Continue an active filter once per deliberate scroll toward its end.
  // Layout, keyboard, bounce and result updates cannot start more batches.
  void scrollSearchResults(
    ScrollNotification n,
    Object location,
    Object gesture, {
    required bool queue,
  }) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _continuedFilter = false;
    }
    final onward = switch (n) {
      ScrollUpdateNotification() =>
        n.dragDetails != null && (n.scrollDelta ?? 0) > 0,
      OverscrollNotification() => n.dragDetails != null && n.overscroll > 0,
      _ => false,
    };
    if (!onward ||
        _continuedFilter ||
        (queue
            ? remote.readingQueueNames ||
                  remote.queueLoading ||
                  remote.queueNextOffset == null
            : remote.readingFolderNames ||
                  remote.appending ||
                  !remote.listHasMore) ||
        n.metrics.extentAfter > n.metrics.viewportDimension * .75) {
      return;
    }
    _continuedFilter = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tab.value == (queue ? 2 : 1)) {
        unawaited(
          queue
              ? remote.readQueueNames(location, gesture)
              : remote.readFolderNames(location, gesture),
        );
      }
    });
  }

  void checkNext(ScrollMetrics metrics, int tab) {
    if (_nearEndScheduled || metrics.axis != Axis.vertical) return;
    final atTop = metrics.pixels <= metrics.minScrollExtent;
    // A read also scrolls the player's live list. Keep search and playlist
    // buttons ready at the top. Still fill short screens when the entire
    // list fits except for the bottom padding.
    final keepTop =
        atTop &&
        tab == 1 &&
        remote.page == 0 &&
        (remote.hasSongSearch || remote.hasPlaylistActions);
    final threshold = keepTop
        ? AppleLibrary.bottomPadding
        : metrics.viewportDimension * (atTop ? 0.45 : 0.9);
    if (metrics.extentAfter > threshold) return;
    final identity = tab == 1 ? remote.listIdentity : remote.queueGesture;
    final count = tab == 1 ? remote.libraryRows.length : remote.queue.length;
    if (tab == 1 ? !remote.canExtendLibrary : !remote.canExtendQueue) return;
    _nearEndScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearEndScheduled = false;
      if (!mounted || _tab.value != tab) return;
      if (tab == 1 &&
          identity == remote.listIdentity &&
          count == remote.libraryRows.length) {
        unawaited(remote.extendLibrary());
      }
      if (tab == 2 &&
          identity == remote.queueGesture &&
          count == remote.queue.length) {
        unawaited(remote.extendQueue());
      }
    });
  }

  // Only a missing list needs a replacement. Expired rows on an existing
  // page must keep their positions until the owner requests another page.
  bool get _needsAppleSection =>
      _tab.value == 1 &&
      remote.appleLibrary &&
      !remote.showingRun &&
      !remote.libraryLoading &&
      remote.assistedReady &&
      remote.can('canBrowse') &&
      (remote.libraryInvalidated ||
          (remote.library.isEmpty &&
              (remote.canWake ||
                  pageMessage.isNotEmpty ||
                  remote.error != null)));

  bool get _showAppleTabs =>
      _tab.value == 1 &&
      remote.appleLibrary &&
      !remote.libraryInvalidated &&
      remote.error == null &&
      !remote.locating &&
      remote.listIssue == null &&
      remote.assistedReady &&
      (pageMessage.isEmpty ||
          remote.libraryLoading ||
          pageMessage == 'Playback request sent.');

  static const _listChanged =
      'The list changed. Tap Library and choose the song again.';
  static const _pageExpired = 'This page expired. Browse the library again.';

  // Specific player prompts stay in charge. Only offer the other destinations
  // when the normal tabs have been replaced by a routine expiry message.
  bool get _otherDownloads =>
      !_showAppleTabs &&
      remote.canWake &&
      remote.error == null &&
      remote.listIssue == null &&
      !remote.locating &&
      const {'', _listChanged, _pageExpired}.contains(pageMessage);

  Widget _openAppleSection() {
    final section = remote.recoverySection;
    final page = remote.sectionLocation;
    final scope = remote.scope;
    final others = _otherDownloads;
    final gesture = remote.playbackGesture;
    VoidCallback? open(String name) =>
        perform(remote.action('canBrowse'), () async {
          if (_needsAppleSection &&
              remote.scope == scope &&
              identical(page, remote.sectionLocation) &&
              section == remote.recoverySection &&
              (name == section || _otherDownloads)) {
            await remote.openSection(name);
          }
        }, playback: true);

    return ListView(
      key: ValueKey((page, section)),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        // Keep the primary button above all explanatory copy at large type.
        KeyedSubtree(
          key: ObjectKey(gesture),
          child: primaryAction('Open $section', open(section)),
        ),
        if (others) ...[
          label(
            MediaQuery.textScalerOf(context).scale(16) > 28
                ? 'Browse'
                : 'Other downloads',
            heading: true,
          ),
          AppleDownloads(
            key: ValueKey((gesture, section)),
            ios: apple,
            section: section,
            action: open,
          ),
        ] else if (_showAppleTabs)
          label('Choose a section above or reopen $section.'),
      ],
    );
  }

  Widget musicList(Object location) {
    final tab = _tab.value;
    final isQueue = tab == 2;
    if (!isQueue && remote.findingCovers) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator.adaptive(),
              const SizedBox(height: 16),
              Text(remote.coverProgress, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              if (apple)
                CupertinoButton(
                  onPressed: remote.stopFindingCovers,
                  child: const Text('Stop'),
                )
              else
                TextButton(
                  onPressed: remote.stopFindingCovers,
                  child: const Text('Stop'),
                ),
            ],
          ),
        ),
      );
    }
    if (!isQueue && remote.appleLibrary && remote.showingRun) {
      return AppleLibrary(
        key: ValueKey(location),
        remote: remote,
        ios: apple,
        location: location,
        listController:
            remote.appleSection == 'Songs' || remote.hasPlaylistActions
            ? _appleList
            : null,
        onNext: (metrics) => checkNext(metrics, 1),
        footer: libraryFooter(),
      );
    }
    if (_needsAppleSection) return _openAppleSection();
    // Refresh and the full queue range describe the unfiltered queue.
    // Keep one count for matches so the first result stays in reach.
    final before = isQueue
        ? (remote.queueQuery.trim().isEmpty ? queueHeader() : <Widget>[])
        : libraryHeader();
    final after = isQueue ? queueFooter() : libraryFooter();
    final rows = isQueue ? remote.queue : remote.libraryRows;
    final searching = isQueue ? remote.searchingQueue : remote.searchingFolder;
    final query = isQueue ? remote.queueQuery : remote.folderQuery;
    final filter = searching ? query.trim().toLowerCase() : '';
    final searchLocation = isQueue
        ? remote.queueLocation
        : remote.musicFolderLocation;
    final gesture = isQueue ? remote.queueFilter : remote.listIdentity;
    // These are positions in the original checked list. Never look up a
    // result by name, visible order or an obsolete copy of the file handle.
    final matches = filter.isEmpty
        ? null
        : [
            for (var i = 0; i < rows.length; i++)
              if (textValue(rows[i]['title']).toLowerCase().contains(filter)) i,
          ];
    if (matches != null && searchLocation != null && gesture != null) {
      final more = isQueue
          ? remote.queueNextOffset != null
          : remote.listHasMore;
      final loading = isQueue
          ? remote.queueLoading || remote.readingQueueNames
          : remote.appending || remote.readingFolderNames;
      final checked = rows.length;
      final total = isQueue ? remote.queueTotal : remote.library['total'];
      final coverage = more && total is int && total > checked
          ? '$checked of $total checked'
          : '$checked checked';
      final count = switch (matches.length) {
        0 => 'No matches',
        1 => '1 match',
        final n => '$n matches',
      };
      after
        ..clear()
        ..add(Semantics(liveRegion: true, child: label('$count · $coverage')))
        ..addAll([
          if (loading)
            pageIndicator(true)
          else if (more)
            action(
              isQueue
                  ? 'Search further in queue'
                  : 'Search further in this folder',
              perform(
                !remote.busy,
                () => isQueue
                    ? remote.readQueueNames(searchLocation, gesture)
                    : remote.readFolderNames(searchLocation, gesture),
              ),
              icon: Icons.search,
            ),
        ]);
    }
    final visible = matches?.length ?? rows.length;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth == 0) checkNext(n.metrics, tab);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth != 0) return false;
          if (matches != null && searchLocation != null && gesture != null) {
            scrollSearchResults(n, searchLocation, gesture, queue: isQueue);
          }
          if (n is ScrollStartNotification && n.dragDetails != null ||
              n is ScrollUpdateNotification && n.dragDetails != null ||
              n is OverscrollNotification && n.dragDetails != null) {
            remote.userScrolled(tab);
          }
          if (n is ScrollUpdateNotification ||
              n is OverscrollNotification ||
              n is ScrollEndNotification) {
            checkNext(n.metrics, tab);
          }
          return false;
        },
        child: ListView.builder(
          // Keep the normal scroll position, but do not store search terms
          // in PageStorage. A fresh edit starts the results at the top.
          key: matches == null
              ? PageStorageKey(location)
              : ObjectKey(isQueue ? remote.queueFilter : remote.folderFilter),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            20,
            !isQueue && remote.showingRun ? 2 : 16,
            20,
            32,
          ),
          itemCount: before.length + visible + after.length,
          itemBuilder: (context, i) {
            if (i < before.length) return before[i];
            final index = i - before.length;
            if (index < visible) {
              final original = matches?[index] ?? index;
              return musicRow(rows[original], queue: isQueue, index: original);
            }
            return after[index - visible];
          },
        ),
      ),
    );
  }

  // Keep the status row the same height when a message replaces the tabs.
  // A retry always opens a category. It never repeats a song selection.
  Widget sectionStatus(double height) {
    final section = remote.recoverySection;
    final scope = remote.scope;
    final label = 'Reload $section';
    final location = remote.sectionLocation;
    final key = ValueKey((location, section, 'reload'));
    // A failed read can leave the same rows on screen, disabled. Put the
    // way back where the tabs were. Keep specific player warnings intact.
    final expired = remote.libraryInvalidated && remote.showingRun;
    final missing = _needsAppleSection;
    final onTap = perform(
      remote.action('canBrowse') &&
          remote.assistedReady &&
          !remote.libraryLoading,
      () async {
        if (scope == remote.scope &&
            section == remote.recoverySection &&
            identical(location, remote.sectionLocation) &&
            (!missing || _needsAppleSection) &&
            (!expired || remote.libraryInvalidated)) {
          await remote.openSection(section);
        }
      },
      playback: true,
    );
    Widget status() => Row(
      children: [
        Expanded(
          child: missing
              ? _readableStatus(
                  height.clamp(48, double.infinity),
                  'Library',
                  _browsingMessage(),
                )
              : statusPanel(height),
        ),
        KeyedSubtree(
          key: ObjectKey(remote.playbackGesture),
          child: reloadButton(key, label, onTap),
        ),
      ],
    );
    final canExplain =
        expired &&
        onTap != null &&
        remote.error == null &&
        remote.listIssue == null &&
        !remote.locating &&
        const {
          '',
          _listChanged,
          _pageExpired,
          'Playback request sent.',
          'Waiting for source…',
        }.contains(pageMessage);
    if (!canExplain) return status();
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = MediaQuery.textScalerOf(context).scale(16);
        if (height < 48 || size > 21 || bounds.maxWidth < size * 15 + 44) {
          return status();
        }
        return Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: const Text('List changed'),
              ),
            ),
            SizedBox(
              height: 48,
              key: key,
              child: apple
                  ? CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onPressed: onTap,
                      child: Text(
                        label,
                        style: TextStyle(
                          color: _readableActionBlue.resolveFrom(context),
                        ),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: onTap,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(label),
                    ),
            ),
          ],
        );
      },
    );
  }

  // Reading player pages can wake the screen. Keep the confirmation bound
  // to the exact library view that was visible when the button was tapped.
  Widget? _libraryCoverAction() {
    if (remote.findingCovers) return null;
    final folders = remote.appleSection == 'Playlists';
    final songs = remote.appleSection == 'Songs';
    final total = remote.missingLibraryCovers;
    final location = remote.listLocation;
    final identity = remote.listIdentity;
    if (location == null || total == 0) return null;
    Future<void> ask() async {
      if (!identical(location, remote.listLocation) ||
          !identical(identity, remote.listIdentity)) {
        return;
      }
      final visible = _appleList.visibleRows(location);
      final proceed = await showAdaptiveDialog<bool>(
        context: context,
        builder: (context) {
          Widget choice(String label, bool go) {
            void select() => Navigator.pop(context, go);
            return apple
                ? CupertinoDialogAction(onPressed: select, child: Text(label))
                : TextButton(onPressed: select, child: Text(label));
          }

          return AlertDialog.adaptive(
            scrollable: true,
            title: const Text('Find missing covers'),
            content: Text(
              folders
                  ? 'Open ${total == 1 ? "one playlist" : "up to $total playlists"} on the player to save missing pictures. This works offline, can wake the player and returns to the top of Playlists.'
                  : songs
                  ? 'Check Downloads for ${total == 1 ? "one title" : "up to $total titles"} and return to your place if the list still matches. This works offline and can wake the player.'
                  : 'Search Downloads for ${total == 1 ? "one missing cover" : "up to $total missing covers"} and return to your place if the playlist still matches. This works offline and can wake the player.',
            ),
            actions: [choice('Cancel', false), choice('Find covers', true)],
          );
        },
      );
      if (proceed != true ||
          !mounted ||
          _tab.value != 1 ||
          !identical(location, remote.listLocation) ||
          !identical(identity, remote.listIdentity) ||
          remote.missingLibraryCovers != total) {
        return;
      }
      var interrupted = false;
      final count = await remote.findLibraryCovers(
        location,
        visible: visible,
        onInterrupted: () => interrupted = true,
      );
      if (!mounted || _tab.value != 1 || count == null && !interrupted) return;
      final message = switch (count) {
        null =>
          'Cover search stopped. Reopen ${songs ? "Songs" : "Playlists"} to check the list.',
        0 => 'No exact cover matches in Downloads.',
        1 => 'Found 1 cover.',
        _ => 'Found $count covers.',
      };
      if (apple) {
        await showAdaptiveDialog<void>(
          context: context,
          builder: (dialog) => CupertinoAlertDialog(
            title: Text(message),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }

    final action = remote.busy || remote.libraryLoading ? null : ask;
    return apple
        ? CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: action,
            child: const Icon(
              CupertinoIcons.photo_on_rectangle,
              semanticLabel: 'Find missing covers',
            ),
          )
        : IconButton(
            tooltip: 'Find missing covers',
            onPressed: action,
            icon: const Icon(Icons.image_search_outlined),
          );
  }

  Widget _sectionCovers() {
    final repair =
        remote.appleSection == 'Playlists' || remote.appleSection == 'Songs'
        ? _libraryCoverAction()
        : null;
    final save = SaveCovers(
      key: ValueKey(remote.listLocation),
      remote: remote,
      ios: apple,
      compact: repair != null,
    );
    return repair == null
        ? save
        : Row(mainAxisSize: MainAxisSize.min, children: [repair, save]);
  }

  Widget libraryShortcuts(Object location, Widget? covers) =>
      ValueListenableBuilder(
        valueListenable: _appleList,
        child: covers,
        builder: (context, away, child) {
          final playlist = remote.hasPlaylistActions;
          final label = playlist
              ? 'Back to playlist controls'
              : 'Search in Songs';
          void showTop() => _appleList.reveal(
            location,
            () =>
                mounted &&
                _tab.value == 1 &&
                !remote.libraryInvalidated &&
                (playlist ? remote.hasPlaylistActions : remote.hasSongSearch) &&
                identical(location, remote.listLocation),
            focusSearch: !playlist,
            beforeJump: () => remote.pauseLibraryPaging(location),
          );
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (identical(away, location))
                SizedBox(
                  key: ObjectKey(location),
                  width: 48,
                  child: apple
                      ? Tooltip(
                          message: label,
                          excludeFromSemantics: true,
                          child: CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: showTop,
                            child: Icon(
                              playlist
                                  ? CupertinoIcons.arrow_up_to_line
                                  : CupertinoIcons.search,
                              semanticLabel: label,
                            ),
                          ),
                        )
                      : IconButton(
                          tooltip: label,
                          onPressed: showTop,
                          icon: Icon(
                            playlist
                                ? Icons.vertical_align_top_rounded
                                : Icons.search,
                          ),
                        ),
                ),
              ?child,
            ],
          );
        },
      );

  Widget reloadButton(Key key, String label, VoidCallback? onTap) =>
      SizedBox.square(
        key: key,
        dimension: 48,
        child: apple
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: onTap,
                child: Icon(CupertinoIcons.refresh, semanticLabel: label),
              )
            : Tooltip(
                message: label,
                excludeFromSemantics: true,
                child: IconButton(
                  onPressed: onTap,
                  icon: Icon(Icons.refresh, semanticLabel: label),
                ),
              ),
      );

  Widget searchField(Object location, {required bool queue}) {
    final hint = queue ? 'Find in queue' : 'Find in folder';
    void change(String value) => queue
        ? remote.editQueueSearch(location, value)
        : remote.editFolderSearch(location, value);
    void submit(String _) => FocusScope.of(context).unfocus();
    return SizedBox(
      key: ObjectKey(location),
      height: apple ? 44 : 40,
      child: apple
          ? PhoneSearchField(
              autofocus: true,
              placeholder: hint,
              onChanged: change,
              onSubmitted: submit,
            )
          : TextField(
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textInputAction: TextInputAction.search,
              onChanged: change,
              onSubmitted: submit,
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                prefixIcon: const Icon(Icons.search, size: 21),
                prefixIconConstraints: const BoxConstraints(minWidth: 38),
                border: const OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                ),
                contentPadding: const EdgeInsetsDirectional.only(
                  top: 8,
                  bottom: 8,
                  end: 10,
                ),
              ),
            ),
    );
  }

  Widget queueRefresh() => reloadButton(
    ValueKey(('refresh-queue', remote.queueGesture)),
    'Refresh queue',
    perform(
      remote.can('canReadQueue') && !remote.queueLoading,
      () => remote.readQueue(),
    ),
  );

  Widget searchActions(Object location, {required bool queue}) {
    final searching = queue ? remote.searchingQueue : remote.searchingFolder;
    final label = queue
        ? (searching ? 'Close queue search' : 'Search queue')
        : (searching ? 'Close folder search' : 'Search this folder');
    final gesture = queue ? remote.queueGesture : remote.listIdentity;
    void toggle() {
      if (queue) {
        if (!identical(gesture, remote.queueGesture)) return;
        if (searching) {
          remote.closeQueueSearch(location);
        } else {
          remote.startQueueSearch(location);
        }
      } else {
        if (!identical(gesture, remote.listIdentity)) return;
        if (searching) {
          remote.closeFolderSearch(location);
        } else {
          remote.startFolderSearch(location);
        }
      }
    }

    final ready = queue
        ? !remote.busy && !remote.queueLoading
        : remote.canNavigateLibrary;
    final action = searching || ready ? toggle : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (queue || remote.canSearchFolder)
          Tooltip(
            key: ValueKey((location, searching)),
            message: label,
            excludeFromSemantics: true,
            child: SizedBox(
              width: apple && searching ? 70 : 48,
              height: 48,
              child: apple
                  ? CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: action,
                      child: searching
                          ? Semantics(
                              label: label,
                              excludeSemantics: true,
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('Cancel', maxLines: 1),
                              ),
                            )
                          : Icon(CupertinoIcons.search, semanticLabel: label),
                    )
                  : IconButton(
                      onPressed: action,
                      icon: Icon(
                        searching ? Icons.close : Icons.search,
                        semanticLabel: label,
                      ),
                    ),
            ),
          ),
        if (queue && !searching) queueRefresh(),
        if (!queue && !searching)
          reloadButton(
            ValueKey((location, 'reload')),
            'Reload folder',
            perform(
              !remote.busy && !remote.libraryLoading,
              () => remote.reloadMusicFolder(location),
            ),
          ),
      ],
    );
  }

  // Replace just the source toolbar. In particular, keep the list's
  // padding, viewport, page storage and row heights throughout retries.
  Widget folderConnectionBar(double height) => SizedBox(
    height: height,
    child: Row(
      children: [
        SizedBox.square(
          dimension: 44,
          child: Icon(
            apple
                ? CupertinoIcons.antenna_radiowaves_left_right
                : Icons.bluetooth_searching,
            color: apple ? ink.accent : Theme.of(context).colorScheme.primary,
          ),
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                remote.connectionPhase == 'waiting'
                    ? 'Waiting for player…'
                    : 'Reconnecting…',
                maxLines: 1,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        ),
        _endConnectionButton(compact: true),
      ],
    ),
  );

  Widget stableBrowsingContent(Widget content) => LayoutBuilder(
    builder: (context, bounds) {
      final libraryTab = _tab.value == 1;
      final waiting = libraryTab && remote.waitingForFolder;
      if (!remote.authorized && !waiting) return content;
      if (libraryTab && libraryUnavailable && !remote.hasLibraryChoices) {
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
      // Reserve two lines even before an error arrives. A status change
      // must not clip the second line or move a file under a held finger.
      final height =
          (libraryTab &&
                      (remote.hasLibraryChoices || waiting) &&
                      scaledBody <= 16
                  ? 48.0
                  : statusHeight)
              .clamp(0.0, bounds.maxHeight * 0.35);
      final sections = libraryTab && remote.appleLibrary;
      // In landscape the title bar and bottom navigation use much of the
      // available space. The section icons fit beside the source switch.
      final inlineSections =
          compact && bounds.maxWidth >= (hasNowPlaying ? 386 : 338);
      final showSections = _showAppleTabs;
      final volumeFits = bounds.maxWidth >= (hasNowPlaying ? 434 : 386);
      // A large font can leave more height than width beside the source
      // picker. Stack the two shortcuts in the existing status area.
      final stackVolume = !volumeFits && height >= 96 && !inlineSections;
      const toolbarKey = ValueKey('library-browse-toolbar');
      return Column(
        children: [
          if (compact && waiting)
            Padding(
              key: toolbarKey,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: folderConnectionBar(height < 54 ? 54 : height),
            )
          else if (compact)
            Padding(
              key: toolbarKey,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if (libraryTab) libraryBrowseAction(compact: true),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: showSections && inlineSections
                          ? SizedBox(
                              height: 48,
                              child: AppleSections(remote: remote, ios: apple),
                            )
                          : sections && !showSections
                          ? sectionStatus(height)
                          : statusPanel(height),
                    ),
                  ),
                  if (stackVolume && remote.deviceVolume != null)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrowsingVolumeButton(remote),
                        if (hasNowPlaying) playbackShortcut(),
                      ],
                    )
                  else ...[
                    if (volumeFits && remote.deviceVolume != null)
                      BrowsingVolumeButton(remote),
                    if (hasNowPlaying) playbackShortcut(),
                  ],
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
                  child: waiting
                      ? folderConnectionBar(54)
                      : libraryBrowseAction(shortLabel: shortLabel),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                height: sections ? 48 : height,
                child: showSections
                    ? AppleSections(remote: remote, ios: apple)
                    : sections
                    ? sectionStatus(48)
                    : statusPanel(height),
              ),
            ),
          ],
          if (compact &&
              sections &&
              !inlineSections &&
              bounds.maxHeight >= 174 &&
              (showSections || !_needsAppleSection))
            SizedBox(
              height: 48,
              child: showSections
                  ? AppleSections(remote: remote, ios: apple)
                  : null,
            ),
          const Divider(height: 1),
          // The keyboard can switch this column between compact and full
          // toolbars. Keep the same list and focused field across both.
          Expanded(
            key: const ValueKey('browse-content'),
            child: AbsorbPointer(absorbing: waiting, child: content),
          ),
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
      final collection = _tab.value == 1 && remote.showingRun;
      final destination = remote.openingDestination;
      final heading = textValue(remote.library['title']);
      final title = _tab.value == 0
          ? (remote.hasSavedPlayer ? remote.savedPlayerName : 'DX340')
          : collection && destination != null
          ? 'Opening $destination…'
          : collection && heading.isNotEmpty
          ? heading
          : _tabs[_tab.value];
      final leading = collection && remote.canGoBack;
      final folder = collection ? remote.musicFolderLocation : null;
      final queue = _tab.value == 2 ? remote.queueLocation : null;
      final location = folder ?? queue;
      final search =
          location != null &&
              (queue != null ? remote.searchingQueue : remote.searchingFolder)
          ? searchField(location, queue: queue != null)
          : null;
      final sectionAction = location != null
          ? searchActions(location, queue: queue != null)
          : collection && remote.appleLibrary && remote.appleSection.isEmpty
          ? _libraryCoverAction()
          : _tab.value == 2 && remote.authorized && remote.queue.isNotEmpty
          ? queueRefresh()
          : collection &&
                remote.appleSection.isNotEmpty &&
                remote.appleLibrary &&
                remote.can('canReadCovers') &&
                !remote.libraryInvalidated
          ? _sectionCovers()
          : null;
      final barAction = _tab.value == 0 && remote.authorized
          ? reloadButton(
              ValueKey(('player', remote.playbackGesture)),
              'Refresh player',
              perform(true, () => remote.command('GET_STATE'), playback: true),
            )
          : collection &&
                !remote.libraryInvalidated &&
                (remote.hasSongSearch || remote.hasPlaylistActions)
          ? libraryShortcuts(remote.listLocation!, sectionAction)
          : sectionAction;
      final parentLocation = remote.listLocation;
      final goUp = perform(
        remote.can('canBrowse') &&
            remote.canNavigateLibrary &&
            !remote.libraryInvalidated &&
            (!remote.assisted || remote.assistedReady),
        () async {
          if (identical(parentLocation, remote.listLocation)) {
            await remote.back();
          }
        },
      );
      // A tab alone is not a browse location. Inheriting another folder's saved
      // offset can put a different song under a finger when a fast page arrives.
      final Object scrollContext = switch (_tab.value) {
        1 when remote.showingRun => (
          'collection',
          remote.scope,
          remote.listScrollLocation,
        ),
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
        3 => ('setup', _connectionScreen),
        _ => ('tab', _tab.value, remote.authorized),
      };
      // Reset a deep scroll when an offer, permission prompt or failure replaces
      // the current screen. A reconnect must never hide its action offscreen.
      final position =
          remote.authorized || remote.waitingForFolder || _tab.value == 3
          ? scrollContext
          : ('connection', _tab.value, _connectionScreen);
      final content = browsing
          ? musicList(position)
          : ListView(
              key: PageStorageKey(position),
              padding: apple
                  ? const EdgeInsets.fromLTRB(16, 10, 16, 24)
                  : const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: _tab.value == 3 ? setupView() : player(),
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
            scaffoldBackgroundColor: ink.canvas,
            barBackgroundColor: ink.canvas,
            primaryContrastingColor: const CupertinoDynamicColor.withBrightness(
              color: CupertinoColors.white,
              darkColor: CupertinoColors.black,
            ),
          ),
          child: CupertinoPageScaffold(
            navigationBar: CupertinoNavigationBar(
              backgroundColor: ink.canvas,
              border: null,
              trailing: barAction,
              leading: leading
                  ? CupertinoButton(
                      key: ValueKey(parentLocation),
                      padding: EdgeInsets.zero,
                      onPressed: goUp,
                      child: const Icon(
                        CupertinoIcons.back,
                        semanticLabel: 'Back to parent',
                      ),
                    )
                  : null,
              middle:
                  search ??
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: browsing ? 860 : 620,
                          ),
                          child: browsing
                              ? stableBrowsingContent(content)
                              : content,
                        ),
                      ),
                    ),
                  ),
                  // CupertinoTabScaffold normally supplies this chrome behavior;
                  // this shared shell composes the same fixed-height bar directly.
                  navigationBar(
                    MediaQuery.withNoTextScaling(
                      child: CupertinoTabBar(
                        currentIndex: _tab.value,
                        activeColor: ink.accent,
                        inactiveColor: ink.secondary,
                        backgroundColor: ink.panel,
                        iconSize: 25,
                        border: Border(
                          top: BorderSide(color: ink.line, width: .6),
                        ),
                        onTap: tapTab,
                        items: [
                          for (var i = 0; i < 4; i++)
                            BottomNavigationBarItem(
                              icon: Icon(
                                const [
                                  CupertinoIcons.play_circle,
                                  CupertinoIcons.music_albums,
                                  CupertinoIcons.music_note_list,
                                  CupertinoIcons.gear_alt,
                                ][i],
                                key: ValueKey('tab-$i'),
                              ),
                              activeIcon: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: ink.tint,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 1,
                                  ),
                                  child: Icon(
                                    const [
                                      CupertinoIcons.play_circle_fill,
                                      CupertinoIcons.music_albums_fill,
                                      CupertinoIcons.music_note_list,
                                      CupertinoIcons.gear_alt_fill,
                                    ][i],
                                    key: ValueKey('tab-$i'),
                                  ),
                                ),
                              ),
                              label: _tabs[i],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return PopScope(
        canPop: search == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || search == null) return;
          if (queue != null) {
            remote.closeQueueSearch(queue);
          } else {
            remote.closeFolderSearch(folder!);
          }
        },
        child: Scaffold(
          appBar: AppBar(
            actions: [?barAction],
            leading: leading
                ? IconButton(
                    key: ValueKey(parentLocation),
                    onPressed: goUp,
                    tooltip: 'Back to parent',
                    icon: const Icon(Icons.arrow_back),
                  )
                : null,
            title:
                search ??
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: collection && remote.appleLibrary
                      ? const TextStyle(
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.6,
                          fontSize: 25,
                        )
                      : null,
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
          bottomNavigationBar: navigationBar(
            NavigationBar(
              selectedIndex: _tab.value,
              onDestinationSelected: tapTab,
              destinations: [
                for (var i = 0; i < 4; i++)
                  NavigationDestination(
                    icon: Icon(icons[i], key: ValueKey('tab-$i')),
                    label: _tabs[i],
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
