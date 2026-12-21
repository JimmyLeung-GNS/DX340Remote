import 'dart:async';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'lyrics.dart';
import 'remote.dart';

/// Own the clock and scroll position here, never in a list of songs. A manual
/// scroll stays where the user left it until Follow is pressed.
class LyricReader extends StatefulWidget {
  const LyricReader({
    super.key,
    required this.remote,
    required this.document,
    required this.offset,
    required this.translation,
    required this.size,
    required this.caption,
    required this.credits,
    required this.ios,
  });
  final Remote remote;
  final LyricDocument document;
  final int offset;
  final bool translation;
  final double size;
  final String caption;
  final String credits;
  final bool ios;

  @override
  State<LyricReader> createState() => _LyricReaderState();
}

class _LyricReaderState extends State<LyricReader> {
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  Timer? _clock;
  int _index = -1;
  bool _follow = true;
  bool _first = true;
  (Size, double, bool)? _layout;
  int _generation = 0;
  bool get _ready =>
      widget.document.timed && widget.remote.progress.hasCurrentPosition;
  int get _current {
    final p = widget.remote.progress;
    if (!_ready || p.positionMs == p.durationMs) return -1;
    return widget.document.indexAt(p.positionMs! + widget.offset);
  }

  @override
  void initState() {
    super.initState();
    _sync(force: true);
  }

  @override
  void didUpdateWidget(LyricReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = widget.document != oldWidget.document;
    if (changed) {
      _keys.clear();
      _first = true;
    }
    _sync(
      force:
          changed ||
          widget.offset != oldWidget.offset ||
          widget.translation != oldWidget.translation ||
          widget.size != oldWidget.size,
    );
  }

  void _sync({bool force = false}) {
    _clock?.cancel();
    _clock = null;
    final current = _current;
    if (current != _index || force) {
      _index = current;
      if (_follow) _reveal();
    }
    final p = widget.remote.progress;
    if (!_ready || !p.ticking) return;
    // Schedule the next real line. Re-anchor when a source observation arrives.
    final lines = widget.document.lines;
    final next = current + 1;
    final at = next < lines.length
        ? lines[next].atMs! - widget.offset
        : p.durationMs!;
    final wait = (at.clamp(0, p.durationMs!) - p.positionMs!) / p.rate;
    _clock = Timer(Duration(milliseconds: wait.ceil().clamp(40, 30000)), () {
      if (mounted) setState(() => _sync());
    });
  }

  void _reveal({bool reflow = false}) {
    final revision = ++_generation;
    final target = _index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_follow ||
          revision != _generation ||
          !_scroll.hasClients) {
        return;
      }
      final item = _keys[target]?.currentContext;
      if (item == null) {
        if (target < 0 &&
            widget.remote.progress.positionMs !=
                widget.remote.progress.durationMs) {
          _scroll.jumpTo(0);
        }
        return;
      }
      final instant =
          reflow || _first || MediaQuery.disableAnimationsOf(context);
      _first = false;
      unawaited(
        Scrollable.ensureVisible(
          item,
          alignment: .38,
          duration: Duration(milliseconds: instant ? 0 : 310),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.document;
    final ready = _ready;
    final animate = !MediaQuery.disableAnimationsOf(context);
    final muted = Colors.white.withValues(
      alpha: MediaQuery.highContrastOf(context) ? .88 : .72,
    );
    final style = TextStyle(
      inherit: true,
      fontFamily: widget.ios ? 'CupertinoSystemDisplay' : 'Roboto',
      fontSize: widget.size,
      height: 1.26,
      letterSpacing: -.5,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );
    final bottom = ready
        ? (MediaQuery.sizeOf(context).height * .29).clamp(72.0, 260.0)
        : 44.0;
    Widget row(int i, LyricLine line) {
      final selected = ready && _index == i;
      if (line.text.isEmpty) {
        return SizedBox(
          key: _keys.putIfAbsent(i, GlobalKey.new),
          height: 36,
          child: selected
              ? const Align(
                  alignment: Alignment.centerLeft,
                  child: Icon(
                    CupertinoIcons.ellipsis,
                    semanticLabel: 'Instrumental break',
                    color: Colors.white70,
                  ),
                )
              : null,
        );
      }
      return Semantics(
        key: _keys.putIfAbsent(i, GlobalKey.new),
        container: true,
        selected: selected,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: ready ? 11 : 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedDefaultTextStyle(
                duration: Duration(milliseconds: animate ? 180 : 0),
                style: style.copyWith(
                  color: selected
                      ? const Color(0xffc3f3ff)
                      : !ready
                      ? Colors.white
                      : muted,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
                child: Text(
                  line.text,
                  key: selected ? const ValueKey('lyric-current') : null,
                ),
              ),
              if (widget.translation && line.translation.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  line.translation,
                  style: style.copyWith(
                    fontSize: widget.size * .73,
                    fontWeight: FontWeight.w500,
                    color: selected ? Colors.white : muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final words = NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (ready &&
            _follow &&
            (n is ScrollStartNotification && n.dragDetails != null ||
                n is UserScrollNotification &&
                    n.direction != ScrollDirection.idle)) {
          setState(() {
            _follow = false;
            _generation++;
          });
        }
        return false;
      },
      child: SingleChildScrollView(
        key: const ValueKey('lyric-words'),
        controller: _scroll,
        physics: widget.ios ? const BouncingScrollPhysics() : null,
        padding: EdgeInsets.fromLTRB(24, 18, 24, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.caption.isNotEmpty) ...[
              Text(
                widget.caption,
                style: TextStyle(
                  color: muted,
                  fontSize: 14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
            ],
            for (final (i, line) in doc.lines.indexed) row(i, line),
            if (widget.credits.isNotEmpty) ...[
              const SizedBox(height: 26),
              Text(
                widget.credits,
                style: TextStyle(fontSize: 16, color: muted),
              ),
            ],
          ],
        ),
      ),
    );
    // Fade partial lines below the title and above the controls. Leave short
    // viewports, plain transcripts and high-contrast text at full opacity.
    final fade = ready && !MediaQuery.highContrastOf(context);
    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, box) {
            // Wrapping changes every preceding row's height. Re-anchor even
            // when a paused recording has not delivered a new time sample.
            final layout = (
              box.biggest,
              MediaQuery.textScalerOf(context).scale(widget.size),
              MediaQuery.boldTextOf(context),
            );
            if (_layout != null && _layout != layout && ready && _follow) {
              _reveal(reflow: true);
            }
            _layout = layout;
            if (!fade || box.maxHeight < 300) return words;
            final edge = 18 / box.maxHeight;
            return ShaderMask(
              key: const ValueKey('lyric-edges'),
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, edge, 1 - edge, 1],
              ).createShader(bounds),
              child: words,
            );
          },
        ),
        if (!_follow && ready)
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF192343),
                  minimumSize: const Size(44, 46),
                ),
                icon: const Icon(CupertinoIcons.waveform, size: 20),
                onPressed: () => setState(() {
                  _follow = true;
                  _reveal();
                }),
                label: const Text('Follow'),
              ),
            ),
          ),
      ],
    );
  }
}
