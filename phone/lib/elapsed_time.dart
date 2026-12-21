import 'dart:async';
import 'package:flutter/material.dart';
import 'ios_style.dart';
import 'remote.dart';

/// The clock updates its own labels. It never rebuilds song lists or lyric lines.
class ElapsedTime extends StatefulWidget {
  const ElapsedTime({super.key, required this.remote, this.lyrics = false});
  final bool lyrics;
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

  bool _visible = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _syncTimer();
  }

  void _syncTimer() {
    if (!_visible || !widget.remote.progress.ticking) {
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
        : 'last reported';
    if (widget.lyrics) {
      if (!progress.hasCurrentPosition) return const SizedBox.shrink();
      final current = time(progress.positionMs),
          duration = time(progress.durationMs);
      const style = TextStyle(
        fontSize: 12,
        color: Colors.white70,
        fontFeatures: [FontFeature.tabularFigures()],
      );
      return Semantics(
        label: 'Elapsed $current of $duration, $kind',
        child: ExcludeSemantics(
          child: Row(
            children: [
              Text(current, style: style),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: LinearProgressIndicator(
                    key: const ValueKey('lyrics-progress'),
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: Colors.white24,
                    color: const Color(0xffc3f3ff),
                    value: (progress.positionMs! / progress.durationMs!).clamp(
                      0.0,
                      1.0,
                    ),
                  ),
                ),
              ),
              Text(duration, style: style),
            ],
          ),
        ),
      );
    }
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final ink = PhoneInk(context);
    final elapsed = Text(
      '${time(progress.positionMs)} / ${time(progress.durationMs)} · $kind',
      // A running clock should not interrupt screen-reader speech each second.
      semanticsLabel:
          'Elapsed ${time(progress.positionMs)} of ${time(progress.durationMs)}, $kind',
      style: ios
          ? TextStyle(
              fontSize: 13,
              color: ink.secondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            )
          : null,
    );
    if (!ios) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: elapsed,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: LinearProgressIndicator(
              minHeight: 4,
              borderRadius: BorderRadius.circular(5),
              backgroundColor: ink.line,
              color: ink.accent,
              value: progress.hasCurrentPosition
                  ? (progress.positionMs! / progress.durationMs!).clamp(
                      0.0,
                      1.0,
                    )
                  : 0,
            ),
          ),
          const SizedBox(height: 5),
          elapsed,
        ],
      ),
    );
  }
}

String time(dynamic value) {
  if (value is! num || !value.isFinite || value < 0) return '--:--';
  final seconds = value.toInt() ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
