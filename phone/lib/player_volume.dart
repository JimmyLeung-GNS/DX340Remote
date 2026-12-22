import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'ios_style.dart';
import 'remote.dart';

/// Only a fresh state can re-enable a volume control after an uncertain change.
class RefreshVolume extends StatelessWidget {
  const RefreshVolume(this.remote, {super.key});
  final Remote remote;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Refresh volume',
    onPressed: remote.refreshVolume,
    icon: Icon(
      Theme.of(context).platform == TargetPlatform.iOS
          ? CupertinoIcons.refresh
          : Icons.refresh,
    ),
  );
}

/// The number is a level in the player's own units. A drag previews locally
/// and sends just one command on release. A track tap never changes volume.
class PlayerVolume extends StatefulWidget {
  const PlayerVolume({
    required this.remote,
    required this.value,
    required this.gesture,
    super.key,
  });
  final Remote remote;
  final DeviceVolume value;
  final Object gesture;

  @override
  State<PlayerVolume> createState() => _PlayerVolumeState();
}

class _PlayerVolumeState extends State<PlayerVolume> {
  int? preview;
  int drag = 0;
  bool adjusting = false;
  bool confirming = false;
  bool get apple => Theme.of(context).platform == TargetPlatform.iOS;
  bool get enabled => widget.remote.canSetLevel && !confirming;

  void cancelDrag() {
    drag++;
    adjusting = false;
    if (preview != null) setState(() => preview = null);
  }

  Future<bool> confirm(int from, int to) async {
    final title = Text('Raise volume to $to?');
    final detail = Text(
      'The DX340 is at $from. This will raise it by ${to - from} steps.',
    );
    final remote = widget.remote;
    final gesture = widget.gesture;
    final navigator = Navigator.of(context, rootNavigator: true);
    late final Route<bool> route;
    var retired = false;
    void finish(bool accepted) {
      if (!retired && route.isCurrent) navigator.pop(accepted);
    }

    // Retire only this dialog. A later sheet or another Navigator route
    // might be above it when the player changes output or the phone sleeps.
    void checkTarget() {
      if (retired ||
          (remote.canSetLevel && identical(gesture, remote.volumeGesture))) {
        return;
      }
      retired = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route, false);
      });
    }

    route = apple
        ? CupertinoDialogRoute<bool>(
            context: context,
            builder: (_) => CupertinoAlertDialog(
              title: title,
              content: detail,
              actions: [
                CupertinoDialogAction(
                  isDefaultAction: true,
                  onPressed: () => finish(false),
                  child: const Text('Cancel'),
                ),
                CupertinoDialogAction(
                  isDestructiveAction: true,
                  onPressed: () => finish(true),
                  child: Text('Set to $to'),
                ),
              ],
            ),
          )
        : DialogRoute<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: title,
              content: detail,
              actions: [
                TextButton(
                  onPressed: () => finish(false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => finish(true),
                  child: Text('Set to $to'),
                ),
              ],
            ),
          );
    remote.addListener(checkTarget);
    try {
      final accepted = await navigator.push<bool>(route);
      return accepted == true && !retired;
    } finally {
      remote.removeListener(checkTarget);
    }
  }

  Future<void> apply(int target) async {
    final level = widget.value.level;
    final gesture = widget.gesture;
    if (!enabled ||
        target == level ||
        !identical(gesture, widget.remote.volumeGesture)) {
      return;
    }
    final largeIncrease = target - level > 5;
    if (largeIncrease) {
      setState(() => confirming = true);
      final accepted = await confirm(level, target);
      if (!mounted) return;
      setState(() => confirming = false);
      if (!accepted ||
          !enabled ||
          !identical(gesture, widget.remote.volumeGesture)) {
        return;
      }
    }
    await widget.remote.setVolumeLevel(
      target,
      gesture: gesture,
      confirmIncrease: largeIncrease,
    );
  }

  Future<void> release(double level) async {
    final issued = drag;
    // Flutter also ends a slider interaction on PointerCancel. Let that event
    // finish routing before deciding whether there was a deliberate release.
    await Future<void>.value();
    if (!mounted || issued != drag || !adjusting) return;
    final value = level.round();
    cancelDrag();
    await apply(value);
  }

  @override
  void didUpdateWidget(PlayerVolume oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!enabled || !identical(oldWidget.gesture, widget.gesture)) {
      drag++;
      adjusting = false;
      preview = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final volume = widget.value;
    final theme = Theme.of(context);
    final ink = PhoneInk(context);
    final primary = apple ? ink.accent : theme.colorScheme.primary;
    final tint = apple ? ink.tint : theme.colorScheme.secondaryContainer;
    final secondary = apple
        ? ink.secondary
        : theme.colorScheme.onSurfaceVariant;
    final label = textValue(widget.remote.volume['outputLabel']);
    final level = preview ?? volume.level;
    final heading = widget.remote.canRefreshVolume
        ? 'Last volume'
        : widget.remote.checkingVolume
        ? 'Checking volume…'
        : preview != null
        ? 'Volume preview'
        : 'Volume';
    Widget step(int delta) {
      final target = volume.level + delta;
      final available =
          enabled &&
          preview == null &&
          target >= volume.minimum &&
          target <= volume.maximum;
      return IconButton(
        tooltip: delta < 0 ? 'Volume down' : 'Volume up',
        icon: Icon(
          delta < 0 ? Icons.remove_rounded : Icons.add_rounded,
          size: 26,
        ),
        onPressed: available ? () => apply(target) : null,
        style: IconButton.styleFrom(
          backgroundColor: tint,
          foregroundColor: primary,
          disabledForegroundColor: secondary,
          disabledBackgroundColor: tint.withValues(alpha: .36),
          minimumSize: const Size(48, 48),
          maximumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
        ),
      );
    }

    final slider = Listener(
      onPointerCancel: (_) => cancelDrag(),
      child: Semantics(
        label: 'Player volume',
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 5,
            activeTrackColor: primary,
            inactiveTrackColor: secondary.withValues(alpha: .28),
            thumbColor: primary,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: Slider(
            min: volume.minimum.toDouble(),
            max: volume.maximum.toDouble(),
            divisions: volume.maximum - volume.minimum,
            value: level.toDouble(),
            // A quick drag can cross the thumb before gesture recognition.
            // Slide relative to the current level without jumping on a tap.
            allowedInteraction: SliderInteraction.slideOnly,
            semanticFormatterCallback: (v) =>
                '${v.round()} of ${volume.maximum}',
            onChangeStart: (_) {
              drag++;
              adjusting = true;
            },
            onChanged: enabled
                ? (v) {
                    if (adjusting) setState(() => preview = v.round());
                  }
                : null,
            onChangeEnd: release,
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.remote.canRefreshVolume)
              RefreshVolume(widget.remote)
            else
              Icon(
                apple
                    ? CupertinoIcons.speaker_2_fill
                    : Icons.volume_up_outlined,
                color: primary,
                size: 21,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                heading,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: apple ? ink.text : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$level',
              semanticsLabel: '$heading $level',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: preview != null ? primary : (apple ? ink.text : null),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth < 220) {
              return Column(
                children: [
                  slider,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [step(-1), step(1)],
                  ),
                ],
              );
            }
            return Row(
              children: [
                step(-1),
                Expanded(child: slider),
                step(1),
              ],
            );
          },
        ),
        if (label.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 3),
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: secondary),
            ),
          ),
      ],
    );
  }
}
