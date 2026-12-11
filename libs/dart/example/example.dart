import 'package:earthmetrictime/earthmetrictime.dart';

void main() {
  final t =
      EmtInstant.parse('2026@346.534'); // strict; throws EmtFormatException
  print('$t  ${t.stamp(3)}  ${t.time()}  ${t.spoken()}');
  print(t.words(EmtWordsStyle.display)); // Thursday · week 50 · Q4
  print(t.words()); // the 11th Thursday of Q4 2026
  print(EmtInstant.parseWords('Thursday of week 50, 2026').date()); // 2026@346
  print(
      t.nextQuarterly(3, 1).date()); // next third Monday of a quarter: 2027@014
  print(t.words(EmtWordsStyle.moon)); // moon 13, day 11, 2026
  print(emtFormatDuration(BigInt.from(2 * emtCentiday),
      unit: EmtDurationUnit.centidays, precision: 0)); // 2cd
  print(emtDurationWords(
      BigInt.from(30 * 60) * BigInt.from(1000000000))); // 2 centi
  print(t.toDateTime()); // 2026-12-10 12:48:57.600Z
  print(EmtInstant.fromDateTime(DateTime.utc(2027, 1, 1))
      .date()); // 2026@368: the week-year is not the Gregorian year
  print(EmtInstant.now());
}
