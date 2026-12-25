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
    widget.remote.mangoTimer.addListener(_remoteChanged);
    _syncTimer();
  }

  @override
  void didUpdateWidget(ElapsedTime oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remote != widget.remote) {
      oldWidget.remote.removeListener(_remoteChanged);
      oldWidget.remote.mangoTimer.removeListener(_remoteChanged);
      widget.remote.addListener(_remoteChanged);
      widget.remote.mangoTimer.addListener(_remoteChanged);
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
    _timer?.cancel();
    _timer = null;
    final progress = widget.remote.progress;
    if (!_visible || widget.remote.mirrorsMango || !progress.ticking) return;
    final now = progress.positionMs!;
    final boundary = (now ~/ 1000 + 1) * 1000;
    final ms = (boundary.clamp(0, progress.durationMs!) - now) / progress.rate;
    // Wake at the player's next second, including after a seek or fresh state.
    // A delayed frame must not shift every later tick.
    _timer = Timer(Duration(milliseconds: ms.clamp(1, 30000).ceil()), () {
      _syncTimer();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.remote.removeListener(_remoteChanged);
    widget.remote.mangoTimer.removeListener(_remoteChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.remote.progress;
    final direct = widget.remote.mirrorsMango;
    final timer = direct ? widget.remote.mangoTimer.value : null;
    final position = direct ? timer?.position : progress.positionMs;
    final current = time(position);
    final duration = time(progress.durationMs);
    final fraction = position != null && progress.hasCurrentPosition
        ? (position / progress.durationMs!).clamp(0.0, 1.0)
        : 0.0;
    final kind = !widget.remote.authorized
        ? 'cached'
        : direct
        ? timer == null
              ? 'Mango timer unavailable'
              : timer.stale
              ? 'last seen on Mango'
              : 'Mango'
        : progress.needsRefresh
        ? 'refresh for current time'
        : progress.estimated
        ? 'estimated'
        : 'last reported';
    if (widget.lyrics) {
      if (!progress.hasCurrentPosition && !direct) {
        return const SizedBox.shrink();
      }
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
              Text(
                timer?.stale == true ? 'Last $current' : current,
                style: style,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: LinearProgressIndicator(
                    key: const ValueKey('lyrics-progress'),
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: Colors.white24,
                    color: const Color(0xffc3f3ff),
                    value: fraction,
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
      '$current / $duration · $kind',
      // A running clock should not interrupt screen-reader speech each second.
      semanticsLabel: 'Elapsed $current of $duration, $kind',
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
              value: fraction,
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
