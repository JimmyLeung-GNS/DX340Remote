import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'apple_library.dart';
import 'playback_shortcut.dart';
import 'remote.dart';

/// The text belongs to one visible sheet for one exact playing item. Never
/// restore it from navigation history, an earlier reply or an app snapshot.
Future<void> showTrackLyrics(
  BuildContext context,
  Remote remote,
  String key,
  bool ios,
) async {
  if (!remote.canOpenLyrics || remote.lyricsKey != key) return;
  unawaited(remote.requestLyrics(key));
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .88,
        child: SafeArea(
          top: false,
          child: AnimatedBuilder(
            animation: remote,
            builder: (context, _) {
              final active =
                  key == remote.lyricsKey &&
                  (remote.fetchingLyrics || remote.lyrics != null);
              final result = active ? remote.lyrics : null;
              final text = textValue(result?['text']);
              final credits = textValue(result?['credits']);
              final theme = Theme.of(context);
              final screen = MediaQuery.sizeOf(context);
              final large = MediaQuery.textScalerOf(context).scale(16) > 24;
              final short = screen.height < 330;
              final showCover = active && screen.width >= (large ? 390 : 320);
              final status = !active
                  ? 'Track or connection changed. Open Lyrics again for the current song.'
                  : switch (textValue(result?['code'])) {
                      'UI_BUSY' =>
                        'Finish the current library action, then open Lyrics again.',
                      'UI_SCREEN_UNLOCK_REQUIRED' =>
                        'Unlock the player to read Apple Music lyrics.',
                      'EXPIRED_ITEM' =>
                        'The track changed. Open Lyrics again for the current song.',
                      'SOURCE_TIMEOUT' =>
                        'The player didn’t answer. Try Lyrics again.',
                      'UI_FOREGROUND_REQUIRED' || 'UI_ACTION_INTERRUPTED' =>
                        'Apple Music couldn’t open its lyrics panel. Check the player for a prompt.',
                      _ =>
                        'Apple Music didn’t show lyrics for this track. Some songs need an internet connection on the player.',
                    };
              void close() => Navigator.pop(context);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 12, 12),
                    child: Row(
                      children: [
                        if (showCover) ...[
                          Cover(remote.artwork, size: 46),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                active
                                    ? textValue(remote.state['title'])
                                    : 'Lyrics',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (active && !short)
                                Text(
                                  textValue(remote.state['artist']),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (active)
                          PlaybackShortcut(
                            remote: remote,
                            ios: ios,
                            lyricsKey: key,
                          ),
                        if (ios)
                          CupertinoButton(
                            onPressed: close,
                            padding: EdgeInsets.zero,
                            child: const Icon(
                              CupertinoIcons.xmark_circle_fill,
                              semanticLabel: 'Close lyrics',
                            ),
                          )
                        else
                          IconButton(
                            onPressed: close,
                            tooltip: 'Close lyrics',
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: active && remote.fetchingLyrics
                        ? const Center(
                            child: CircularProgressIndicator.adaptive(
                              semanticsLabel: 'Reading lyrics from Apple Music',
                            ),
                          )
                        : ListView(
                            padding: EdgeInsets.fromLTRB(
                              24,
                              short ? 8 : 24,
                              24,
                              48,
                            ),
                            children: [
                              if (active && short)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    textValue(remote.state['artist']),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              if (text.isNotEmpty) ...[
                                if (result?['excerpt'] == true)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 20),
                                    child: Text('Visible lines on the player'),
                                  ),
                                Text(
                                  text,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        height: 1.48,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -.4,
                                      ),
                                ),
                                if (credits.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 28),
                                    child: Text(
                                      credits,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                              ] else
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    status,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  } finally {
    remote.dismissLyrics();
  }
}
