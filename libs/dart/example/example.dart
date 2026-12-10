import 'package:earthmetrictime/earthmetrictime.dart';

void main() {
  final t =
      EmtInstant.parse('2026@346.534'); // strict; throws EmtFormatException
  print('$t  ${t.stamp(3)}  ${t.time()}  ${t.spoken()}');
  print(
      'week-year ${t.weekYear}, day ${t.day}, weekday ${t.weekday} (0 = Monday)');
  print(t.toDateTime()); // 2026-12-10 12:48:57.600Z
  print(EmtInstant.fromDateTime(DateTime.utc(2027, 1, 1))
      .date()); // 2026@368: the week-year is not the Gregorian year
  print(EmtInstant.now());
}
