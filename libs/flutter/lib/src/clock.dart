import 'dart:async';

import 'package:earthmetrictime/earthmetrictime.dart';
import 'package:flutter/widgets.dart';

import 'formatter.dart';
import 'theme.dart';

/// Monospaced font fallbacks for stamps: the platform's own, nothing bundled.
const List<String> _monoFallback = ['Roboto Mono', 'SF Mono', 'Menlo', 'Consolas', 'monospace'];

/// A stamp such as `2026@346.534`: monospaced and shown verbatim, left to right in
/// every locale (a stamp has one written form everywhere, SPEC section 3).
///
/// A stamp has the shape of an e-mail address, so it must never be auto-linked (SPEC
/// section 4). This widget draws plain text with no gesture recognisers; do not pass
/// stamps through linkifying widgets.
class EmtStampText extends StatelessWidget {
  final EmtInstant instant;

  /// Fraction digits, 0 to 18. 0 shows the date alone, `2026@346`. The default is 3,
  /// the display precision of SPEC section 3, while the core `EmtInstant.stamp()`
  /// defaults to 5, the storage precision.
  final int precision;
  final TextStyle? style;

  /// The text colour; by default the primary colour from [EmtTheme], or for the
  /// platform brightness.
  final Color? color;

  const EmtStampText(this.instant, {super.key, this.precision = 3, this.style, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = EmtColors.resolve(context);
    final text = instant.stamp(precision);
    final widget = Text(
      text,
      // Read as a date and time, not as "2026 at 346 dot 534" spelled like an address.
      semanticsLabel: '${instant.weekYear} at day ${instant.day}${precision > 0 ? ', ${instant.spoken()}' : ''}',
      style: TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: _monoFallback,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? colors.primary,
      ).merge(style),
    );
    return Directionality(textDirection: TextDirection.ltr, child: widget);
  }
}

/// The reading: the point (a solid disc in the accent colour) and the digits, `.534`.
/// With [precision] 5 the two extra digits are half-size and secondary.
class EmtReading extends StatelessWidget {
  final EmtInstant instant;
  final int precision;
  final double digitSize;

  /// Colours; by default those from [EmtTheme], or for the platform brightness.
  final EmtColors? colors;

  const EmtReading(this.instant, {super.key, this.precision = 3, this.digitSize = EmtMetrics.digitSize, this.colors})
      : assert(precision == 3 || precision == 5, 'the face shows three digits, or five');

  @override
  Widget build(BuildContext context) {
    final colors = this.colors ?? EmtColors.resolve(context);
    final digits = EmtFormatter.digits(instant, precision);
    final base = TextStyle(
      fontSize: digitSize,
      height: 1.0,
      fontWeight: FontWeight.w300,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: colors.primary,
    );
    // A number reads left to right in every locale: pin the direction so that under
    // Arabic or Hebrew the point stays in front of the digits.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          // The point sits on the baseline like a full stop. It is placed through a text
          // span so that it shares the digits' baseline whatever the font.
          Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.aboveBaseline,
                  baseline: TextBaseline.alphabetic,
                  child: Container(
                    key: const ValueKey('emt-point'),
                    width: digitSize * EmtMetrics.pointDiameter,
                    height: digitSize * EmtMetrics.pointDiameter,
                    decoration: BoxDecoration(color: colors.sun, shape: BoxShape.circle),
                  ),
                ),
              ],
            ),
            style: base,
          ),
          SizedBox(width: digitSize * EmtMetrics.pointGap),
          Text(digits.substring(0, 3), key: const ValueKey('emt-digits'), style: base),
          if (precision > 3)
            Text(
              digits.substring(3),
              key: const ValueKey('emt-extra-digits'),
              style: base.copyWith(fontSize: digitSize * EmtMetrics.extraDigitScale, color: colors.secondary),
            ),
        ],
      ),
    );
  }
}

/// The day as a horizontal line: `.000` at the left end, the next `.000` at the right,
/// in every locale (the line is a number line, not text, so it does not mirror).
/// The part that has gone by is sun-coloured, the rest a quiet track; the point rides
/// just above the line at the present moment; nine ticks below mark the decidays.
/// Decorative: the digits say everything, so it is excluded from semantics.
class EmtDayLine extends StatelessWidget {
  /// The fraction of the day elapsed, 0 to 1.
  final double fraction;

  /// Colours; by default those from [EmtTheme], or for the platform brightness.
  final EmtColors? colors;

  const EmtDayLine({super.key, required this.fraction, this.colors});

  /// For an instant. (The fraction is a double only here, for drawing.)
  EmtDayLine.at(EmtInstant t, {super.key, this.colors}) : fraction = t.nsOfDay / emtNanosPerDay;

  static const double height = EmtMetrics.linePointDiameter +
      EmtMetrics.linePointClearance +
      EmtMetrics.lineThickness +
      2 +
      EmtMetrics.tickHeight;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors ?? EmtColors.resolve(context);
    // Fills the available width; where that is unbounded (inside a Row, for example) it
    // falls back to the face's maximum width instead of failing layout.
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: height,
          width: constraints.hasBoundedWidth ? constraints.maxWidth : EmtMetrics.maxWidth,
          child: CustomPaint(painter: _DayLinePainter(fraction.clamp(0.0, 1.0), colors)),
        ),
      ),
    );
  }
}

class _DayLinePainter extends CustomPainter {
  final double fraction;
  final EmtColors colors;
  _DayLinePainter(this.fraction, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    const r = EmtMetrics.linePointDiameter / 2;
    const lineTop = EmtMetrics.linePointDiameter + EmtMetrics.linePointClearance;
    const t = EmtMetrics.lineThickness;
    final x = size.width * fraction;
    final radius = const Radius.circular(t / 2);
    canvas.drawRRect(RRect.fromLTRBR(0, lineTop, size.width, lineTop + t, radius), Paint()..color = colors.track);
    if (x > 0) {
      canvas.drawRRect(RRect.fromLTRBR(0, lineTop, x, lineTop + t, radius), Paint()..color = colors.sun);
    }
    canvas.drawCircle(Offset(x.clamp(r, size.width - r), r), r, Paint()..color = colors.sun);
    final tick = Paint()..color = colors.tertiary.withValues(alpha: EmtMetrics.tickOpacity);
    for (var k = 1; k <= 9; k++) {
      final tx = size.width * k / 10 - EmtMetrics.tickWidth / 2;
      canvas.drawRect(Rect.fromLTWH(tx, lineTop + t + 2, EmtMetrics.tickWidth, EmtMetrics.tickHeight), tick);
    }
  }

  @override
  bool shouldRepaint(_DayLinePainter old) => old.fraction != fraction || old.colors != colors;
}

/// The Earth Metric Time face: label, reading, day line, stamp, the calendar line
/// (`Thursday · week 50 · Q4`) and the date in words (`the 11th Thursday of Q4 2026`).
///
/// It keeps itself up to date with a timer that fires exactly when the reading changes:
/// every milliday (86.4 s) at three digits, every 10 micro (0.864 s) at five. Nothing else moves.
/// Tapping the reading switches between three and five digits when [toggleOnTap] is true.
///
/// The reading is brought up to date when the app returns to the foreground, since
/// timers do not run while it is suspended.
///
/// For screen readers the whole face is one node whose label is the spoken time
/// ("five thirty-four E M T") followed by the day number and the date in words.
///
/// Inside a parent of unbounded width (a `Row`) the face takes [EmtMetrics.maxWidth].
class EmtClock extends StatefulWidget {
  /// Three digits (the default) or five.
  final int precision;

  /// Whether tapping the reading switches between three and five digits.
  final bool toggleOnTap;

  /// Called when the precision changes by tapping, so that the choice can be remembered.
  final ValueChanged<int>? onPrecisionChanged;

  /// Size of the digits in logical pixels (before the text scale factor).
  final double digitSize;

  final bool showLabel;
  final bool showStamp;
  final bool showCalendarLine;

  /// Whether to show the date in words, `the 11th Thursday of Q4 2026`.
  final bool showWords;

  /// Colours; by default those from [EmtTheme], or for the platform brightness.
  final EmtColors? colors;

  /// The source of the current instant. Override in tests.
  final EmtInstant Function() now;

  const EmtClock({
    super.key,
    this.precision = 3,
    this.toggleOnTap = true,
    this.onPrecisionChanged,
    this.digitSize = EmtMetrics.digitSize,
    this.showLabel = true,
    this.showStamp = true,
    this.showCalendarLine = true,
    this.showWords = true,
    this.colors,
    this.now = EmtInstant.now,
  }) : assert(precision == 3 || precision == 5, 'the face shows three digits, or five');

  @override
  State<EmtClock> createState() => _EmtClockState();
}

class _EmtClockState extends State<EmtClock> with WidgetsBindingObserver {
  late int _precision = widget.precision;
  late EmtInstant _instant = widget.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Timers stop while the app is suspended, and the wall clock may have been corrected
    // meanwhile: read the time afresh on resume (_tick reschedules).
    if (state == AppLifecycleState.resumed) _tick();
  }

  @override
  void didUpdateWidget(EmtClock old) {
    super.didUpdateWidget(old);
    if (old.precision != widget.precision) {
      _precision = widget.precision;
      _tick();
    } else if (old.now != widget.now) {
      _tick();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(EmtFormatter.untilNextChange(_instant, _precision), _tick);
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _instant = widget.now());
    _schedule();
  }

  void _toggle() {
    setState(() => _precision = _precision == 3 ? 5 : 3);
    widget.onPrecisionChanged?.call(_precision);
    _tick();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors ?? EmtColors.resolve(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final size = widget.digitSize;
    final gap = SizedBox(height: size * EmtMetrics.blockSpacing);
    final t = _instant;

    Widget reading =
        EmtReading(t, key: ValueKey(EmtFormatter.digits(t, 3)), precision: _precision, digitSize: size, colors: colors);
    if (!reduceMotion) {
      // A digit change is a calm cross-fade; with reduced motion it simply changes.
      reading = AnimatedSwitcher(
        duration: EmtMetrics.digitChange,
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        layoutBuilder: (current, previous) =>
            Stack(alignment: Alignment.centerLeft, children: [...previous, if (current != null) current]),
        child: reading,
      );
    }
    // The reading never overflows its column: on a narrow surface it scales down instead.
    reading = FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: reading);
    if (widget.toggleOnTap) {
      reading = GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggle, child: reading);
    }

    return Semantics(
      container: true,
      label: EmtFormatter.semanticsLabel(t),
      onTapHint: widget.toggleOnTap ? (_precision == 3 ? 'show five digits' : 'show three digits') : null,
      onTap: widget.toggleOnTap ? _toggle : null,
      liveRegion: false, // a clock must not interrupt the screen reader every time it changes
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: EmtMetrics.maxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showLabel) ...[
                Text(
                  'EARTH METRIC TIME',
                  style:
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1.4, color: colors.tertiary),
                ),
                gap,
              ],
              reading,
              gap,
              EmtDayLine.at(t, colors: colors),
              if (widget.showStamp) ...[
                gap,
                EmtStampText(t, precision: _precision, style: const TextStyle(fontSize: 20), color: colors.primary),
              ],
              if (widget.showCalendarLine) ...[
                gap,
                Text(EmtFormatter.calendarLine(t), style: TextStyle(fontSize: 15, color: colors.secondary)),
              ],
              if (widget.showWords) ...[
                SizedBox(height: size * EmtMetrics.blockSpacing / 3),
                Text(EmtFormatter.words(t), style: TextStyle(fontSize: 15, color: colors.secondary)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
