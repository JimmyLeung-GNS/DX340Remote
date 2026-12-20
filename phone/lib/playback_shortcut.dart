import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'remote.dart';

/// One explicit desired state. A sheet may restrict this action to one track.
class PlaybackShortcut extends StatelessWidget {
  const PlaybackShortcut({
    super.key,
    required this.remote,
    required this.ios,
    this.lyricsKey,
  });

  final Remote remote;
  final bool ios;
  final String? lyricsKey;

  @override
  Widget build(BuildContext context) {
    final playing = remote.state['playing'] == true;
    final name = playing
        ? 'Pause'
        : remote.caps['restartCurrent'] == true
        ? 'Restart'
        : 'Play';
    final capability = playing ? 'canPause' : 'canPlay';
    final scope = remote.scope;
    final title = remote.state['title'];
    final output = remote.playbackGesture;
    bool available() {
      if (!remote.action(capability) ||
          scope != remote.scope ||
          title != remote.state['title'] ||
          playing != (remote.state['playing'] == true) ||
          (!playing && !identical(output, remote.playbackGesture))) {
        return false;
      }
      if (lyricsKey == null) return true;
      // Reading the source can take a few seconds. Keep Pause available.
      return lyricsKey == remote.lyricsKey &&
          (remote.lyrics != null || playing && remote.fetchingLyrics);
    }

    void change() {
      if (available()) {
        unawaited(
          remote.command('SET_PLAYING', {'playing': !playing}, capability),
        );
      }
    }

    final onPressed = available() ? change : null;
    final icon = playing ? Icons.pause : Icons.play_arrow;
    return SizedBox.square(
      key: ValueKey((
        scope,
        title,
        playing,
        playing ? null : output,
        lyricsKey,
      )),
      dimension: 48,
      child: ios
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPressed,
              child: Icon(icon, semanticLabel: name),
            )
          : IconButton(tooltip: name, onPressed: onPressed, icon: Icon(icon)),
    );
  }
}
