import 'dart:async';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'elapsed_time.dart';
import 'lyrics.dart';
import 'remote.dart';

/// The reader follows timed cues. A manual scroll pauses follow while reading.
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
    this.allowSeek = false,
  });
  final Remote remote;
  final LyricDocument document;
  final int offset;
  final bool translation;
  final double size;
  final String caption;
  final String credits;
  final bool ios;
  final bool allowSeek;

  @override
  State<LyricReader> createState() => _LyricReaderState();
}

class _LyricReaderState extends State<LyricReader> {
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  Timer? _clock;
  Timer? _resume;
  bool _dragging = false;
  bool _running = false;
  int _index = -1;
  bool _follow = true;
  bool _first = true;
  bool _confirming = false;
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
      _resume?.cancel();
      _follow = true;
      _dragging = false;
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
      if (_follow && _ready) _reveal();
    }
    final p = widget.remote.progress;
    final running = _ready && p.ticking;
    if (_running != running) {
      _running = running;
      _scheduleFollow();
    }
    if (!running) return;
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

  void _followNow() {
    _resume?.cancel();
    if (!mounted || !_ready) return;
    setState(() {
      _follow = true;
      _sync(force: true);
    });
  }

  void _scheduleFollow() {
    _resume?.cancel();
    if (_follow || _dragging || !_running || _confirming) return;
    _resume = Timer(const Duration(seconds: 6), () {
      if (mounted && !_dragging && _ready && widget.remote.progress.ticking) {
        _followNow();
      }
    });
  }

  // A tap previews the time. Only the second, explicit action can seek, and
  // only on the recording and output that were visible when the tap began.
  Future<void> _confirmSeek(int ms) async {
    final r = widget.remote;
    final session = r.lyricSession;
    final track = r.transportGesture;
    final output = r.playbackGesture;
    final document = widget.document;
    final offset = widget.offset;
    final ios = widget.ios;
    bool valid() =>
        mounted &&
        widget.allowSeek &&
        identical(document, widget.document) &&
        widget.offset == offset &&
        identical(r, widget.remote) &&
        r.lyricSession == session &&
        r.currentTransport(track) &&
        r.playbackGesture == output &&
        r.canSeekLyrics;
    if (_confirming || session == null || !valid()) return;
    _confirming = true;
    _resume?.cancel();
    final go = await showAdaptiveDialog<bool>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: r,
        builder: (context, _) {
          final current = valid();
          Widget choice(String label, bool result) {
            void finish() => Navigator.pop(dialog, result);
            return ios
                ? CupertinoDialogAction(onPressed: finish, child: Text(label))
                : TextButton(onPressed: finish, child: Text(label));
          }

          return AlertDialog.adaptive(
            scrollable: true,
            title: Text(current ? 'Jump to this line?' : 'Player changed'),
            content: Text(
              current
                  ? (r.state['playing'] == true
                        ? 'Continue the song from this line.'
                        : 'Move to this line and stay paused.')
                  : 'Check the song and output, then tap a line again.',
            ),
            actions: [
              choice(current ? 'Cancel' : 'Close', false),
              if (current) choice('Go to ${time(ms)}', true),
            ],
          );
        },
      ),
    );
    _confirming = false;
    if (!mounted) return;
    if (go != true || !valid() || ModalRoute.of(context)?.isCurrent != true) {
      _scheduleFollow();
      return;
    }
    _follow = true;
    // Never render a guessed position. The next source sample moves the line.
    await r.seekLyricLine(ms, session: session, track: track, output: output);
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
        if (_ready &&
            target < 0 &&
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
    _resume?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.document;
    final ready = _ready;
    final timed = doc.timed;
    final r = widget.remote;
    final seek = ready && widget.allowSeek && r.canSeekLyrics;
    final binding = (r.transportGesture, r.playbackGesture, widget.offset);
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
    final bottom = timed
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
      final ms = seek ? line.atMs! - widget.offset : -1;
      final canJump = ms >= 0 && ms < r.progress.durationMs!;
      final words = Padding(
        padding: EdgeInsets.symmetric(vertical: timed ? 11 : 7),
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
              child: selected && line.words.isNotEmpty
                  ? _TimedWords(line: line, remote: r, offset: widget.offset)
                  : Text(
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
      );
      return Semantics(
        key: _keys.putIfAbsent(i, GlobalKey.new),
        container: true,
        selected: selected,
        button: canJump ? true : null,
        hint: canJump ? 'Jump to ${time(ms)}' : null,
        child: canJump
            ? GestureDetector(
                key: ValueKey((binding, ms)),
                behavior: HitTestBehavior.opaque,
                onTap: () => _confirmSeek(ms),
                child: words,
              )
            : words,
      );
    }

    final words = NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.depth != 0) return false;
        if (ready &&
            (n is ScrollStartNotification && n.dragDetails != null ||
                n is UserScrollNotification &&
                    n.direction != ScrollDirection.idle)) {
          _resume?.cancel();
          _dragging = true;
          if (_follow) {
            setState(() {
              _follow = false;
              _generation++;
            });
          }
        } else if (n is ScrollEndNotification && _dragging) {
          _dragging = false;
          _scheduleFollow();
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
    final fade = timed && !MediaQuery.highContrastOf(context);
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
                onPressed: _followNow,
                label: const Text('Follow'),
              ),
            ),
          ),
      ],
    );
  }
}

// Only the highlighted line rebuilds for a word change. The parent still
// owns all scrolling and the next line boundary, even during a seek.
class _TimedWords extends StatefulWidget {
  const _TimedWords({
    required this.line,
    required this.remote,
    required this.offset,
  });
  final LyricLine line;
  final Remote remote;
  final int offset;

  @override
  State<_TimedWords> createState() => _TimedWordsState();
}

class _TimedWordsState extends State<_TimedWords> {
  Timer? _timer;
  int _index = -1;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_TimedWords oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    _timer?.cancel();
    final p = widget.remote.progress;
    if (!p.hasCurrentPosition) return;
    final now = p.positionMs! + widget.offset;
    final words = widget.line.words;
    final next = words.indexWhere((cue) => cue.ms > now);
    _index = (next < 0 ? words.length : next) - 1;
    if (next < 0 ||
        !p.ticking ||
        words[next].ms - widget.offset >= p.durationMs!) {
      return;
    }
    final wait = ((words[next].ms - now) / p.rate).ceil().clamp(16, 30000);
    _timer = Timer(Duration(milliseconds: wait), () {
      if (mounted) setState(_sync);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final start = _index < 0 ? 0 : line.words[_index].start;
    final end = _index < 0
        ? 0
        : _index + 1 < line.words.length
        ? line.words[_index + 1].start
        : line.text.length;
    return Text.rich(
      TextSpan(
        children: [
          if (start > 0) TextSpan(text: line.text.substring(0, start)),
          if (end > start)
            TextSpan(
              text: line.text.substring(start, end),
              style: const TextStyle(
                color: Colors.white,
                decoration: TextDecoration.underline,
                decorationColor: Color(0xff9cecff),
                decorationThickness: 2,
              ),
            ),
          if (end < line.text.length)
            TextSpan(
              text: line.text.substring(end),
              style: TextStyle(
                color: Colors.white.withValues(
                  alpha: MediaQuery.highContrastOf(context) ? .9 : .74,
                ),
              ),
            ),
        ],
      ),
      key: const ValueKey('lyric-current'),
      semanticsLabel: line.text,
    );
  }
}
