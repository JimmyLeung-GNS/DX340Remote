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

/// Reserve room for the full scale so the slider never moves during a drag.
/// Stack the number under the label before reducing any requested text size.
class VolumeHeading extends StatelessWidget {
  const VolumeHeading({
    required this.heading,
    required this.level,
    required this.leading,
    this.maximum,
    this.color,
    this.help,
    super.key,
  });

  final String heading;
  final int? level;
  final int? maximum;
  final Widget leading;
  final Color? color;
  final Widget? help;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: Theme.of(context).platform == TargetPlatform.iOS
          ? PhoneInk(context).text
          : null,
    );
    final title = Text(heading, style: labelStyle);
    final scaler = MediaQuery.textScalerOf(context);
    final canPreview =
        maximum != null && (heading == 'Volume' || heading == 'Preview');
    final number = Text(
      '$level',
      semanticsLabel: heading == 'Preview'
          ? 'Volume preview $level'
          : '$heading $level',
      maxLines: 1,
      style: TextStyle(
        fontSize: 25,
        fontWeight: FontWeight.w700,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final label = Row(
      children: [
        leading,
        const SizedBox(width: 10),
        Expanded(
          child: ExcludeSemantics(
            excluding: level != null,
            child: canPreview
                ? SizedBox(
                    height: scaler.scale(16) * 1.5,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: title,
                    ),
                  )
                : title,
          ),
        ),
        ?help,
      ],
    );
    if (level == null) return label;
    return LayoutBuilder(
      builder: (context, bounds) {
        final digits = (maximum ?? level).toString().length;
        // Measure one tabular number for this scale. Changing from 99 to
        // 100 must not squeeze the heading or move the active thumb.
        final measure = TextPainter(
          text: TextSpan(
            text: '0' * digits,
            style: DefaultTextStyle.of(context).style.merge(number.style),
          ),
          textScaler: scaler,
          textDirection: Directionality.of(context),
        )..layout();
        final numberWidth = measure.width.ceilToDouble();
        final numberHeight = measure.height.ceilToDouble();
        measure.dispose();
        final needed =
            58 + scaler.scale(16) * 5 + (help == null ? 0 : 124) + numberWidth;
        final value = SizedBox(
          width: numberWidth,
          height: numberHeight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: number,
          ),
        );
        if (bounds.maxWidth < needed) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label,
              Align(alignment: AlignmentDirectional.centerEnd, child: value),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: label),
            const SizedBox(width: 8),
            value,
          ],
        );
      },
    );
  }
}

/// Open a temporary control over Library or Queue without changing tabs,
/// reading another page, or sending a command just to show the level.
class BrowsingVolumeButton extends StatelessWidget {
  const BrowsingVolumeButton(this.remote, {super.key});

  final Remote remote;

  Future<void> _show(BuildContext context, Object gesture) async {
    final navigator = Navigator.of(context);
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final panel = remote.beginBrowsingVolume(gesture);
    if (panel == null) return;
    late final ModalBottomSheetRoute<void> route;
    void stop() => remote.endBrowsingVolume(panel);
    void checkOutput() {
      if (remote.browsingVolumeVisible(panel)) return;
      remote.removeListener(checkOutput);
      // Remove this sheet alone. An increase confirmation or an unrelated
      // dialog can be above it. A reconnect never restores the sheet.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }

    route = ModalBottomSheetRoute<void>(
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: ios
          ? PhoneInk(context).panel
          : Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      builder: (context) => PopScope<void>(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) stop();
        },
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: ListenableBuilder(
              listenable: remote,
              builder: (context, _) {
                final value = remote.deviceVolume;
                if (value == null || !remote.browsingVolumeVisible(panel)) {
                  return const SizedBox.shrink();
                }
                final current = remote.volumeGesture;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            remote.hasSavedPlayer &&
                                    remote.savedPlayerName != 'player'
                                ? remote.savedPlayerName
                                : 'Player',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: ios
                                      ? PhoneInk(context).secondary
                                      : null,
                                  fontWeight: FontWeight.w600,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close volume',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () {
                            if (route.isCurrent) navigator.pop();
                          },
                          icon: Icon(
                            ios
                                ? CupertinoIcons.xmark_circle_fill
                                : Icons.close,
                            color: ios ? PhoneInk(context).secondary : null,
                          ),
                        ),
                      ],
                    ),
                    PlayerVolume(
                      key: ObjectKey(current),
                      remote: remote,
                      value: value,
                      gesture: current,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    remote.addListener(checkOutput);
    try {
      await navigator.push(route);
    } finally {
      remote.removeListener(checkOutput);
      stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final gesture = remote.volumeGesture;
    return SizedBox.square(
      dimension: 48,
      key: ObjectKey(gesture),
      child: IconButton(
        tooltip: 'Show player volume',
        onPressed: () => _show(context, gesture),
        icon: Icon(
          ios ? CupertinoIcons.speaker_2_fill : Icons.volume_up_outlined,
          size: ios ? 22 : 25,
          color: ios
              ? PhoneInk(context).accent
              : Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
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
    final remote = widget.remote;
    final detail = Text(
      '${remote.outputCategory}\nCurrent level $from of ${widget.value.maximum}\nIncrease by ${to - from} steps',
    );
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
              scrollable: true,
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
    final label = widget.remote.outputCategory;
    final level = preview ?? volume.level;
    final heading = widget.remote.canRefreshVolume
        ? 'Last volume'
        : widget.remote.checkingVolume
        ? 'Checking volume…'
        : preview != null
        ? 'Preview'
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
        VolumeHeading(
          heading: heading,
          level: level,
          maximum: volume.maximum,
          color: preview != null ? primary : (apple ? ink.text : null),
          leading: widget.remote.canRefreshVolume
              ? RefreshVolume(widget.remote)
              : Icon(
                  apple
                      ? CupertinoIcons.speaker_2_fill
                      : Icons.volume_up_outlined,
                  color: primary,
                  size: 21,
                ),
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
