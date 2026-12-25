/// Local presentation only; it never issues a playback or Bluetooth request.
class PlaybackProgress {
  PlaybackProgress({int Function()? nowMs}) : _nowMs = nowMs ?? _clock();
  static int Function() _clock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsedMilliseconds;
  }

  static const _maxTime = 9007199254740991;
  final int Function() _nowMs;
  int? _base, durationMs;
  int _anchor = 0;
  double _rate = 0;
  String _sampleId = '';
  String? _blockedSampleId;
  (Object?, Object?)? _scope;
  bool _foreground = true;
  bool _authorized = false;

  static int? _milliseconds(dynamic value) =>
      value is num && value.isFinite && value >= 0 && value <= _maxTime
      ? value.toInt()
      : null;

  int? get positionMs {
    final base = _base;
    if (base == null) return null;
    final elapsed = (_nowMs() - _anchor).clamp(0, _maxTime);
    final position = base + elapsed * _rate;
    return position.clamp(0, durationMs ?? _maxTime).toInt();
  }

  bool get estimated => _rate > 0;
  double get rate => _rate;
  bool get ticking => estimated && positionMs != durationMs;
  bool get needsRefresh =>
      _sampleId.isNotEmpty && _sampleId == _blockedSampleId;
  bool get hasCurrentPosition =>
      _authorized &&
      _foreground &&
      _sampleId.isNotEmpty &&
      _sampleId != _blockedSampleId &&
      _base != null &&
      durationMs != null;

  // Only the lyric scheduler interpolates between real Mango readings.
  // If Android returned the previous track's end, use the displayed second
  // as a new anchor. Leave a valid fractional sample alone.
  bool reconcileMango(int position, {int ageMs = 0}) {
    if (!hasCurrentPosition ||
        !estimated ||
        position < 0 ||
        position > durationMs! ||
        position % 1000 != 0 ||
        (positionMs! - (position + ageMs * _rate)).abs() <= 1500) {
      return false;
    }
    _base = position;
    _anchor = _nowMs() - ageMs;
    return true;
  }

  void _freeze() {
    _base = positionMs;
    _anchor = _nowMs();
    _rate = 0;
  }

  void invalidate() {
    _freeze();
    _authorized = false;
    _blockedSampleId = _sampleId;
  }

  void setForeground(bool value) {
    if (_foreground == value) return;
    _freeze();
    _foreground = value;
    // A fresh host state must arrive after returning to the foreground.
    _blockedSampleId = _sampleId;
  }

  void accept({
    required Map<String, dynamic> state,
    required String sampleId,
    required dynamic ageMs,
    required bool authorized,
    bool keepMangoClock = false,
  }) {
    final scope = (state['source'], state['sourceEpoch']);
    final changedScope = _scope != scope;
    if (!authorized && _authorized) invalidate();
    if (changedScope || sampleId.isEmpty || sampleId != _sampleId) {
      // Mango can republish the old song's end on every state refresh.
      // Preserve an active direct correction only within the same recording.
      final corrected =
          keepMangoClock && !changedScope && estimated && hasCurrentPosition
          ? positionMs
          : null;
      _scope = scope;
      _sampleId = sampleId;
      final duration = _milliseconds(state['duration']);
      durationMs = duration == 0 ? null : duration;
      _base = _milliseconds(state['position']);
      _anchor = _nowMs();
      _rate = 0;
      final age = _milliseconds(ageMs);
      final speed = state['playbackSpeed'];
      if (authorized &&
          _foreground &&
          sampleId.isNotEmpty &&
          sampleId != _blockedSampleId &&
          age != null &&
          _base != null &&
          durationMs != null &&
          state['playing'] == true &&
          speed is num &&
          speed.isFinite &&
          speed > 0 &&
          speed <= 16) {
        _rate = speed.toDouble();
        _anchor -= age;
        if (corrected != null &&
            corrected <= durationMs! &&
            (positionMs! - corrected).abs() > 1500) {
          _base = corrected;
          _anchor += age;
        }
      }
    }
    _authorized = authorized;
    if (!authorized) _blockedSampleId = sampleId;
  }
}
