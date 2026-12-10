import 'dart:convert';
import 'dart:io';

import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../example/lib/main.dart' as example;

/// A clock the test controls: the widget asks it for the time, and the test advances it
/// together with the fake timers.
class FakeClock {
  EmtInstant instant;
  FakeClock(String stamp) : instant = EmtInstant.parse(stamp);
  EmtInstant call() => instant;

  Future<void> advance(WidgetTester tester, Duration d) async {
    instant = instant.add(d);
    await tester.pump(d);
  }
}

Widget host(Widget child,
        {Brightness brightness = Brightness.light,
        bool reduceMotion = false,
        double width = 400,
        TextDirection direction = TextDirection.ltr}) =>
    MediaQuery(
      data: MediaQueryData(platformBrightness: brightness, disableAnimations: reduceMotion, size: Size(width, 480)),
      child: Directionality(
        textDirection: direction,
        child: ColoredBox(
          color: EmtColors.of(brightness).background,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(padding: const EdgeInsets.all(24), child: SizedBox(width: width - 48, child: child)),
          ),
        ),
      ),
    );

String digitsShown(WidgetTester tester) => tester.widgetList<Text>(find.byKey(const ValueKey('emt-digits'))).last.data!;

void main() {
  const milliday = Duration(milliseconds: 86400);

  testWidgets('shows the reading, stamp and calendar line', (tester) async {
    final clock = FakeClock('2026@346.534');
    await tester.pumpWidget(host(EmtClock(now: clock.call)));
    expect(digitsShown(tester), '534');
    expect(find.byKey(const ValueKey('emt-point')), findsOneWidget);
    expect(find.text('EARTH METRIC TIME'), findsOneWidget);
    expect(find.text('2026@346.534'), findsOneWidget);
    expect(find.text('Thursday · week 50 · Q4'), findsOneWidget);
    expect(find.text('the 11th Thursday of Q4 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('emt-extra-digits')), findsNothing);
    // The point is the accent colour and 0.15 of the digit size across.
    final point = tester.widget<Container>(find.byKey(const ValueKey('emt-point')));
    expect((point.decoration! as BoxDecoration).color, EmtColors.light.sun);
    expect(tester.getSize(find.byKey(const ValueKey('emt-point'))).width, closeTo(104 * 0.15, 0.01));
  });

  testWidgets('ticks exactly when the third digit changes, and not before', (tester) async {
    final clock = FakeClock('2026@346.5345'); // half-way through milliday 534
    await tester.pumpWidget(host(EmtClock(now: clock.call, toggleOnTap: false)));
    expect(digitsShown(tester), '534');
    await clock.advance(tester, const Duration(milliseconds: 43100)); // just short of .535
    expect(digitsShown(tester), '534');
    await clock.advance(tester, const Duration(milliseconds: 200)); // across the boundary
    await tester.pump(EmtMetrics.digitChange);
    expect(digitsShown(tester), '535');
    expect(find.text('2026@346.535'), findsOneWidget);
    for (var k = 0; k < 5; k++) {
      await clock.advance(tester, milliday);
    }
    await tester.pump(EmtMetrics.digitChange);
    expect(digitsShown(tester), '540');
    // Rolls over to the next day.
    clock.instant = EmtInstant.parse('2026@346.9995');
    await clock.advance(tester, milliday);
    await clock.advance(tester, milliday);
    await tester.pump(EmtMetrics.digitChange);
    expect(digitsShown(tester), '001');
    expect(find.text('2026@347.001'), findsOneWidget);
    expect(find.text('Friday · week 50 · Q4'), findsOneWidget);
    expect(find.text('the 11th Friday of Q4 2026'), findsOneWidget);
  });

  testWidgets('tapping the reading switches between three digits and five', (tester) async {
    final clock = FakeClock('2026@346.53412');
    final changes = <int>[];
    await tester.pumpWidget(host(EmtClock(now: clock.call, onPrecisionChanged: changes.add)));
    await tester.tap(find.byKey(const ValueKey('emt-digits')));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const ValueKey('emt-extra-digits'))).data, '12');
    expect(find.text('2026@346.53412'), findsOneWidget);
    // The extra digits are half-size and secondary.
    final extra = tester.widget<Text>(find.byKey(const ValueKey('emt-extra-digits')));
    expect(extra.style!.fontSize, 52);
    expect(extra.style!.color, EmtColors.light.secondary);
    // At five digits it ticks every 0.864 s.
    await clock.advance(tester, const Duration(milliseconds: 864));
    expect(tester.widget<Text>(find.byKey(const ValueKey('emt-extra-digits'))).data, '13');
    await tester.tap(find.byKey(const ValueKey('emt-digits')));
    await tester.pump();
    expect(find.byKey(const ValueKey('emt-extra-digits')), findsNothing);
    expect(changes, [5, 3]);
  });

  testWidgets('one semantics node whose label is the spoken time', (tester) async {
    final handle = tester.ensureSemantics();
    final clock = FakeClock('2026@346.534');
    await tester.pumpWidget(host(EmtClock(now: clock.call)));
    final node = tester.getSemantics(find.byType(EmtClock));
    expect(node.label, 'five thirty-four E M T, 2026 day 346, the 11th Thursday of Q4 2026');
    expect(node.label, startsWith(clock.instant.spoken()));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    // The digits, the stamp and the decorative line are not separate nodes.
    expect(find.bySemanticsLabel(RegExp('534')), findsNothing);
    expect(find.bySemanticsLabel('EARTH METRIC TIME'), findsNothing);
    // The label follows the clock: five oh five, zero hundred.
    clock.instant = EmtInstant.parse('2026@346.5049999');
    await clock.advance(tester, milliday);
    await tester.pump(EmtMetrics.digitChange);
    expect(tester.getSemantics(find.byType(EmtClock)).label, startsWith('five oh five E M T'));
    handle.dispose();
  });

  testWidgets('a stamp is plain text, never a link, and is read as a date', (tester) async {
    final handle = tester.ensureSemantics();
    final t = EmtInstant.parse('2026@046.534');
    await tester.pumpWidget(host(EmtStampText(t)));
    expect(find.text('2026@046.534'), findsOneWidget);
    final data = tester.getSemantics(find.byType(EmtStampText)).getSemanticsData();
    expect(data.label, '2026 at day 46, five thirty-four E M T');
    expect(data.flagsCollection.isLink, isFalse);
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    expect(find.byType(GestureDetector), findsNothing);
    final style = tester.widget<Text>(find.text('2026@046.534')).style!;
    expect(style.fontFamily, 'monospace');
    handle.dispose();
  });

  testWidgets('reduced motion: digits change without an animation', (tester) async {
    final clock = FakeClock('2026@346.5345');
    await tester.pumpWidget(host(EmtClock(now: clock.call), reduceMotion: true));
    expect(find.byType(AnimatedSwitcher), findsNothing);
    await clock.advance(tester, milliday);
    expect(digitsShown(tester), '535');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('dark appearance, the leap week, and disposal', (tester) async {
    final clock = FakeClock('2026@368.25'); // 1 January 2027, in the leap week
    await tester.pumpWidget(host(EmtClock(now: clock.call), brightness: Brightness.dark));
    final point = tester.widget<Container>(find.byKey(const ValueKey('emt-point')));
    expect((point.decoration! as BoxDecoration).color, EmtColors.dark.sun);
    expect(find.text('Friday · leap week'), findsOneWidget);
    expect(find.text('leap Friday 2026'), findsOneWidget);
    expect(find.text('2026@368.250'), findsOneWidget);
    // Removing the widget cancels its timer (a pending timer would fail the test).
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('the example app builds and shows a plausible time', (tester) async {
    await tester.pumpWidget(const example.EmtExampleApp());
    expect(find.byType(EmtClock), findsOneWidget);
    expect(digitsShown(tester), matches(RegExp(r'^[0-9]{3}$')));
    await tester.pumpWidget(const SizedBox());
  });

  test('formatter', () {
    final t = EmtInstant.parse('2026@346.53412');
    expect(EmtFormatter.face(t), '.534');
    expect(EmtFormatter.face(t, 5), '.53412');
    expect(EmtFormatter.digits(t, 5), '53412');
    expect(EmtFormatter.weekdayName(t), 'Thursday');
    expect(EmtFormatter.calendarLine(t), 'Thursday · week 50 · Q4');
    expect(EmtFormatter.calendarLine(EmtInstant.parse('2026@368')), 'Friday · leap week');
    expect(EmtFormatter.calendarLineShort(t), 'Thu · W50 · Q4');
    expect(EmtFormatter.calendarLineShort(EmtInstant.parse('2026@368')), 'Fri · W53 · leap');
    expect(EmtFormatter.calendarLineShort(EmtInstant.parse('2026@000')), 'Mon · W1 · Q1');
    expect(EmtFormatter.words(t), 'the 11th Thursday of Q4 2026');
    expect(EmtFormatter.words(t, EmtWordsStyle.season), 'the 11th Thursday of Fall 2026');
    expect(EmtFormatter.semanticsLabel(t), 'five thirty-four E M T, 2026 day 346, the 11th Thursday of Q4 2026');
    expect(EmtFormatter.untilNextChange(EmtInstant.parse('2026@346.534'), 3), const Duration(milliseconds: 86400));
    expect(EmtFormatter.untilNextChange(EmtInstant.parse('2026@346.5349'), 3), const Duration(milliseconds: 8640));
    expect(EmtFormatter.untilNextChange(EmtInstant.parse('2026@346.53412'), 5), const Duration(milliseconds: 864));
    // Never zero, never early: one nanosecond before a change still waits a whole microsecond.
    final almost = EmtInstant.parse('2026@346.535').addNanoseconds(-BigInt.one);
    expect(EmtFormatter.untilNextChange(almost, 3), const Duration(microseconds: 1));
  });

  test('the spoken semantics agree with the shared vectors', () {
    final v = jsonDecode(File('../../vectors/vectors.json').readAsStringSync()) as Map<String, dynamic>;
    final spoken = (v['spoken'] as List<dynamic>).cast<Map<String, dynamic>>();
    expect(spoken.length, 1000);
    for (final c in spoken) {
      final t = EmtInstant.fromUnixDay(20797, (c['millidays'] as int) * 86400000000);
      expect(EmtFormatter.semanticsLabel(t), startsWith(c['text'] as String));
      expect(EmtFormatter.digits(t), (c['millidays'] as int).toString().padLeft(3, '0'));
    }
    // And the widget's dependency passes the instants section here too (a smoke check
    // that the path dependency is the real library).
    final rows = (v['instants'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (final r in rows) {
      final t = EmtInstant.fromUnixNanoseconds(BigInt.parse(r['unix_ns'] as String));
      expect(EmtFormatter.face(t), r['clock3']);
      expect(EmtFormatter.face(t, 5), r['clock5']);
      expect(t.stamp(3), r['stamp3']);
    }
  });

  test('the calendar line and words agree with the shared words vectors', () {
    final v = jsonDecode(File('../../vectors/vectors.json').readAsStringSync()) as Map<String, dynamic>;
    final rows = (v['words'] as List<dynamic>).cast<Map<String, dynamic>>();
    expect(rows.length, 377);
    for (final r in rows) {
      final dayText = r['day'] as String;
      final t = EmtInstant.fromWeekYearDay(r['week_year'] as int, int.parse(dayText.substring(dayText.length - 3)));
      expect(EmtFormatter.calendarLine(t), r['display'], reason: dayText);
      expect(EmtFormatter.words(t), r['quarter'], reason: dayText);
    }
  });

  testWidgets('right-to-left locales: the point stays in front of the digits', (tester) async {
    final clock = FakeClock('2026@346.53412');
    await tester.pumpWidget(host(EmtClock(now: clock.call, precision: 5), direction: TextDirection.rtl));
    final point = tester.getRect(find.byKey(const ValueKey('emt-point')));
    final digits = tester.getRect(find.byKey(const ValueKey('emt-digits')));
    final extra = tester.getRect(find.byKey(const ValueKey('emt-extra-digits')));
    expect(point.left, lessThan(digits.left));
    expect(digits.right, lessThanOrEqualTo(extra.left + 0.001));
    // The stamp is laid out left to right too.
    final stamp = tester.widget<Directionality>(
        find.ancestor(of: find.text('2026@346.53412'), matching: find.byType(Directionality)).first);
    expect(stamp.textDirection, TextDirection.ltr);
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('refreshes when the app returns to the foreground', (tester) async {
    final clock = FakeClock('2026@346.534');
    await tester.pumpWidget(host(EmtClock(now: clock.call)));
    expect(digitsShown(tester), '534');
    // Suspended: the clock moved on 10 millidays but no timer fired.
    clock.instant = EmtInstant.parse('2026@346.544');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(EmtMetrics.digitChange);
    expect(digitsShown(tester), '544');
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('a new now callback is read at once', (tester) async {
    final a = FakeClock('2026@346.534'), b = FakeClock('2026@100.250');
    await tester.pumpWidget(host(EmtClock(now: a.call)));
    await tester.pumpWidget(host(EmtClock(now: b.call)));
    await tester.pump(EmtMetrics.digitChange);
    expect(digitsShown(tester), '250');
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('EmtTheme sets the colours; an explicit argument still wins', (tester) async {
    final clock = FakeClock('2026@346.534');
    // The platform is light but the app forces dark.
    await tester.pumpWidget(host(EmtTheme(colors: EmtColors.dark, child: EmtClock(now: clock.call))));
    Color pointColor() =>
        (tester.widget<Container>(find.byKey(const ValueKey('emt-point'))).decoration! as BoxDecoration).color!;
    expect(pointColor(), EmtColors.dark.sun);
    expect(tester.widget<Text>(find.text('2026@346.534')).style!.color, EmtColors.dark.primary);
    await tester
        .pumpWidget(host(EmtTheme(colors: EmtColors.dark, child: EmtClock(now: clock.call, colors: EmtColors.light))));
    expect(pointColor(), EmtColors.light.sun);
    await tester.pumpWidget(host(EmtTheme(colors: EmtColors.dark, child: EmtStampText(clock.instant))));
    expect(tester.widget<Text>(find.text('2026@346.534')).style!.color, EmtColors.dark.primary);
    await tester.pumpWidget(host(EmtTheme(colors: EmtColors.dark, child: EmtReading(clock.instant))));
    expect(pointColor(), EmtColors.dark.sun);
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('inside a Row (unbounded width) the face lays out at its maximum width', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final clock = FakeClock('2026@346.534');
    await tester.pumpWidget(host(Row(children: [EmtClock(now: clock.call)]), width: 1200));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(EmtDayLine)).width, EmtMetrics.maxWidth);
    await tester.pumpWidget(host(const SizedBox()));
  });

  testWidgets('golden: the face, light and dark', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 340));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final clock = FakeClock('2026@346.534');
    await tester.pumpWidget(host(EmtClock(now: clock.call), width: 400));
    await expectLater(find.byType(ColoredBox).first, matchesGoldenFile('goldens/face_light.png'));
    await tester.pumpWidget(host(EmtClock(now: clock.call, precision: 5), brightness: Brightness.dark, width: 400));
    await expectLater(find.byType(ColoredBox).first, matchesGoldenFile('goldens/face_dark_five_digits.png'));
    await tester.pumpWidget(host(const SizedBox()));
  });
}
