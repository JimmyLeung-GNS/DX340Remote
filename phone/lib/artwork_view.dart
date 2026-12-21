import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'remote.dart';
import 'ios_style.dart';

// Close only this preview when its track changes, even if another route
// has since taken focus. A position update should leave the preview open.
Future<void> _preview(
  BuildContext context,
  Remote remote,
  Object identity,
  Object? Function() current,
  DialogRoute<void> route,
) async {
  if (identity != current()) return;
  final navigator = Navigator.of(context);
  void check() {
    if (identity == current()) return;
    remote.removeListener(check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
  }

  remote.addListener(check);
  try {
    await navigator.push(route);
  } finally {
    remote.removeListener(check);
  }
}

Future<void> showSongDetails(
  BuildContext context,
  Remote remote,
  Object identity,
) {
  final fields = [
    for (final name in ['title', 'artist', 'album'])
      if (textValue(remote.state[name]).trim().isNotEmpty)
        textValue(remote.state[name]),
  ];
  return _preview(
    context,
    remote,
    identity,
    () => remote.songDetailsIdentity,
    DialogRoute<void>(
      context: context,
      builder: (context) {
        void close() => Navigator.pop(context);
        return AlertDialog.adaptive(
          scrollable: true,
          title: const Text('Song details'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final field in fields)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(field),
                ),
            ],
          ),
          actions: [
            if (Theme.of(context).platform == TargetPlatform.iOS)
              CupertinoDialogAction(onPressed: close, child: const Text('Done'))
            else
              TextButton(onPressed: close, child: const Text('Done')),
          ],
        );
      },
    ),
  );
}

/// Enlarge only the art that Player can already show. Never fetch a larger
/// file, store track metadata or restore the dialog after returning.
class ArtworkView extends StatelessWidget {
  const ArtworkView({
    super.key,
    required this.remote,
    required this.ios,
    required this.size,
  });
  final Remote remote;
  final bool ios;
  final double size;

  Future<void> _show(BuildContext context, Object identity) async {
    if (remote.artworkIdentity != identity) return;
    final route = DialogRoute<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) {
        void close() => Navigator.pop(context);
        return Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Semantics(
                    container: true,
                    label: 'Close artwork',
                    button: true,
                    onTap: close,
                    excludeSemantics: true,
                    child: SizedBox.square(
                      dimension: 48,
                      child: ios
                          ? CupertinoButton(
                              onPressed: close,
                              padding: EdgeInsets.zero,
                              child: const Icon(
                                CupertinoIcons.xmark_circle_fill,
                                color: Colors.white,
                              ),
                            )
                          : IconButton(
                              onPressed: close,
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: AnimatedBuilder(
                    animation: remote,
                    builder: (context, _) {
                      final bytes = remote.artwork;
                      if (bytes == null || remote.artworkIdentity != identity) {
                        return const SizedBox.shrink();
                      }
                      return InteractiveViewer(
                        maxScale: 3,
                        child: SizedBox.expand(
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            semanticLabel: 'Album artwork',
                            errorBuilder: (context, error, stack) =>
                                const Center(
                                  child: Text(
                                    'Artwork unavailable',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    await _preview(
      context,
      remote,
      identity,
      () => remote.artworkIdentity,
      route,
    );
  }

  @override
  Widget build(BuildContext context) {
    final identity = remote.artworkIdentity;
    final bytes = remote.artwork;
    final placeholder = ios
        ? RecordSleeve(
            size: size,
            icon: CupertinoIcons.music_note_2,
            seed: textValue(
              remote.state['album'] ?? remote.state['title'],
            ).hashCode,
          )
        : const Icon(Icons.music_note, size: 36);
    final picture = SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ios ? 16 : 12),
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: bytes == null
              ? placeholder
              : Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  semanticLabel: 'Album artwork',
                  errorBuilder: (context, error, stack) => placeholder,
                ),
        ),
      ),
    );
    if (identity == null) return picture;
    void open() => _show(context, identity);
    return Semantics(
      container: true,
      key: ValueKey(identity),
      excludeSemantics: true,
      label: 'Enlarge album artwork',
      button: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(ios ? 16 : 12),
        child: picture,
      ),
    );
  }
}
