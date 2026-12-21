import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The native search field takes an Icon for its zero-padding clear button.
/// Keep the glyph small and give that button a full 44-point hit area.
class _ClearSearchIcon extends Icon {
  const _ClearSearchIcon()
    : super(
        CupertinoIcons.xmark_circle_fill,
        size: 20,
        semanticLabel: 'Clear search',
      );

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: Center(child: super.build(context)),
  );
}

class PhoneSearchField extends StatelessWidget {
  const PhoneSearchField({
    super.key,
    required this.placeholder,
    required this.onChanged,
    required this.onSubmitted,
    this.controller,
    this.focusNode,
    this.autofocus = false,
  });
  final String placeholder;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Semantics(
    label: placeholder,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: CupertinoSearchTextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        placeholder: placeholder,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        suffixInsets: EdgeInsets.zero,
        suffixIcon: const _ClearSearchIcon(),
      ),
    ),
  );
}

/// Palette shared by the four iPhone destinations. Keep light and dark ink
/// independent of the system's default elevated-surface tint.
class PhoneInk {
  PhoneInk(BuildContext context)
    : dark = Theme.of(context).brightness == Brightness.dark,
      contrast = MediaQuery.highContrastOf(context);
  final bool dark;
  final bool contrast;
  static const blue = CupertinoDynamicColor.withBrightnessAndContrast(
    color: Color(0xff0755ba),
    darkColor: Color(0xff89c2ff),
    highContrastColor: Color(0xff003986),
    darkHighContrastColor: Color(0xffc4e1ff),
  );
  Color get accent => dark
      ? (contrast ? blue.darkHighContrastColor : blue.darkColor)
      : (contrast ? blue.highContrastColor : blue.color);
  Color get canvas => dark ? const Color(0xff0e131d) : const Color(0xfff3f6fb);
  Color get panel => dark ? const Color(0xff1a2231) : Colors.white;
  Color get tint => dark ? const Color(0xff203858) : const Color(0xffe5efff);
  Color get text => dark ? const Color(0xfff5f8ff) : const Color(0xff101d32);
  // System red on the pale Player and Setup backgrounds lacks contrast for
  // normal text. Keep status messages and Disconnect readable in both themes.
  Color get warning => dark
      ? (contrast ? const Color(0xffffceca) : const Color(0xffff8b83))
      : (contrast ? const Color(0xff89051c) : const Color(0xffb21d2c));
  Color get secondary => contrast
      ? text
      : dark
      ? const Color(0xffbdcadd)
      : const Color(0xff526078);
  Color get line => (dark ? Colors.white : const Color(0xff163662)).withValues(
    alpha: contrast ? .48 : .13,
  );
  BoxDecoration surface({double radius = 22, bool raised = false}) =>
      BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(radius),
        border: Border.fromBorderSide(BorderSide(color: line, width: .7)),
        boxShadow: !raised
            ? null
            : [
                BoxShadow(
                  color: const Color(
                    0xff071731,
                  ).withValues(alpha: dark ? .32 : .09),
                  offset: const Offset(0, 4),
                  blurRadius: 14,
                ),
              ],
      );
}

/// Give the heading as much of the requested Dynamic Type size as fits.
/// A long device name can wrap without shrinking the rest of the message.
class ConnectionTitle extends StatelessWidget {
  const ConnectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scaler = MediaQuery.textScalerOf(context);
      final style = DefaultTextStyle.of(context).style.merge(
        TextStyle(
          color: PhoneInk(context).text,
          fontSize: 28,
          letterSpacing: -.75,
          fontWeight: FontWeight.w700,
          height: 1.17,
        ),
      );
      if (scaler.scale(28) <= 28) return Text(text, style: style);
      final words = text.split(' ').where((word) => word.length <= 15);
      final measure = TextPainter(
        text: TextSpan(text: words.join('\n'), style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final ratio = (bounds.maxWidth - 8) / measure.width;
      measure.dispose();
      final limit = scaler.scale(28) * ratio / 28;
      return Text(
        text,
        style: style,
        textScaler: scaler.clamp(maxScaleFactor: limit < 1 ? 1 : limit),
      );
    },
  );
}

/// A small, non-interactive illustration of the two pieces of hardware.
/// Uses the same pair of buttons and waves as the app icon.
class LinkIllustration extends StatelessWidget {
  const LinkIllustration({
    super.key,
    required this.connected,
    required this.waiting,
  });
  final bool connected;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    if (screen.height < 540 ||
        MediaQuery.textScalerOf(context).scale(16) > 25 ||
        MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    final height = screen.height < 680
        ? 98.0
        : connected
        ? 125.0
        : 163.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff14273f),
                  Color(0xff183d76),
                  Color(0xff135c7d),
                ],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: CustomPaint(
                painter: _PlayerPair(connected: connected, waiting: waiting),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerPair extends CustomPainter {
  _PlayerPair({required this.connected, required this.waiting});
  final bool connected;
  final bool waiting;
  @override
  void paint(Canvas c, Size size) {
    final s = (size.width / 300).clamp(0.0, size.height / 132);
    c.translate(size.width / 2, size.height / 2);
    c.scale(s);
    final ink = Paint()..isAntiAlias = true;
    const white = Color(0xffe3f1ff);
    const mint = Color(0xff7bf8d9);
    const navy = Color(0xff101e38);
    void rect(double x, double y, double w, double h, double r, Color color) {
      ink
        ..style = PaintingStyle.fill
        ..color = color;
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        ink,
      );
    }

    void dot(double x, double y, double r, Color color) {
      ink
        ..style = PaintingStyle.fill
        ..color = color;
      c.drawCircle(Offset(x, y), r, ink);
    }

    // Concentric rings and marker dots echo the companion's radio waves.
    for (final radius in [
      74.0,
      99.0,
      124.0,
      149.0,
      174.0,
      199.0,
      224.0,
      249.0,
    ]) {
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = white.withValues(alpha: .095);
      c.drawCircle(Offset.zero, radius, ink);
    }
    dot(112, -27, 2.5, mint);
    dot(-116, 15, 2.3, white);
    dot(-95, -38, 1.7, mint);
    dot(94, 38, 1.6, white);
    // Phone, with a small album and track details.
    c.save();
    c.translate(-60, 0);
    c.rotate(-.09);
    rect(-25, -46, 50, 92, 10, white);
    rect(-22.5, -43.5, 45, 87, 8, navy);
    rect(-7, -40, 14, 3.5, 2, const Color(0xff020917));
    rect(-16, -28, 32, 32, 5, const Color(0xff418adc));
    dot(0, -12, 11, const Color(0xff153c6c));
    dot(0, -12, 4, mint);
    rect(-16, 10, 29, 3, 1.5, white);
    rect(-16, 16, 20, 2.5, 1, const Color(0xff91a5c7));
    rect(-16, 25, 32, 1.8, 1, const Color(0xff587599));
    rect(-16, 25, 15, 1.8, 1, mint);
    rect(-8, 38, 16, 1.7, 1, white);
    c.restore();
    // DAP, with a side wheel and playback controls.
    c.save();
    c.translate(60, 0);
    c.rotate(.09);
    rect(24, -24, 4, 12, 1.5, mint);
    rect(-26, -39, 52, 78, 6, white);
    rect(-22, -34, 44, 42, 4, navy);
    for (final (i, h) in [6.0, 16.0, 24.0, 12.0, 20.0, 9.0, 5.0].indexed) {
      rect(-16 + 5.0 * i, -13 - h / 2, 2.7, h, 1.4, mint);
    }
    for (final x in [-14.0, 0.0, 14.0]) {
      dot(x, 21, x == 0 ? 6.5 : 3.5, navy);
    }
    rect(-6, 32, 12, 2, 1, navy);
    c.restore();
    if (connected) {
      dot(0, 0, 14, mint);
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = navy
        ..strokeCap = StrokeCap.round;
      c.drawPath(
        Path()
          ..moveTo(-6, 0)
          ..lineTo(-1, 5)
          ..lineTo(7, -5),
        ink,
      );
    } else {
      for (final x in [-12.0, 0.0, 12.0]) {
        dot(x, 0, waiting ? 3.4 : 2.5, x == 0 ? mint : white);
      }
    }
  }

  @override
  bool shouldRepaint(_PlayerPair oldDelegate) =>
      oldDelegate.connected != connected || oldDelegate.waiting != waiting;
}

/// No downloaded imagery is needed for tracks without an embedded cover.
class RecordSleeve extends StatelessWidget {
  const RecordSleeve({
    super.key,
    required this.size,
    required this.icon,
    this.seed = 0,
  });
  final double size;
  final IconData icon;
  final int seed;
  static const _colors = [
    [Color(0xff0d2857), Color(0xff1557a5), Color(0xff32aca9)],
    [Color(0xff2c214e), Color(0xff704583), Color(0xffcf7791)],
    [Color(0xff0b3343), Color(0xff226d78), Color(0xff44a38c)],
    [Color(0xff242755), Color(0xff5158ac), Color(0xff749dea)],
    [Color(0xff612540), Color(0xffa04956), Color(0xffd8885c)],
  ];
  @override
  Widget build(BuildContext context) {
    final colors = _colors[seed % _colors.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final width in [.56, .68, .80, .92, 1.04, 1.16])
            Positioned(
              width: size * width,
              height: size * width,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .155),
                    width: .8,
                  ),
                ),
              ),
            ),
          Icon(icon, color: Colors.white, size: (size * .41).clamp(14, 54)),
        ],
      ),
    );
  }
}
