# frozen_string_literal: true

require "test_helper"

# SPEC section 3a beyond the vector file: the examples in the SPEC text, the leap week,
# argument checking, and the Ruby-facing API shape.
class WordsTest < Minitest::Test
  E = EarthMetricTime
  T = E::Instant.parse("2026@346.534")

  def test_spec_examples_for_2026_346
    assert_equal "2026 day 346", T.words(:day)
    assert_equal "the 11th Thursday of Q4 2026", T.words(:quarter)
    assert_equal "the 11th Thursday of Q4 2026", T.words
    assert_equal "the 11th Thursday of Fall 2026", T.words(:season)
    assert_equal "the 50th Thursday of 2026", T.words(:year)
    assert_equal "Thursday of week 50, 2026", T.words(:week)
    assert_equal "Thursday · week 50 · Q4", T.words(:display)
    assert_equal "Thursday · week 50 · Q4", T.words("display") # a String style is accepted too
  end

  def test_labels_are_one_based_and_arithmetic_fields_stay_zero_based
    assert_equal [49, 3, 3], [T.week, T.weekday, T.quarter]
    assert_equal [50, 4, 4, 11, "Thursday"],
                 [T.iso_week, T.iso_weekday, T.quarter_number, T.week_of_quarter, T.weekday_name]
    assert_equal({ iso_week: 50, iso_weekday: 4, quarter_number: 4, week_of_quarter: 11,
                   weekday_name: "Thursday", leap_week: false }, T.labels)
    assert_equal 4, T.to_h[:quarter_number]
    assert_equal 3, T.to_h[:quarter]
  end

  def test_the_leap_week_has_no_quarter
    t = E::Instant.from_fields(2026, 367) # 2026 is a long year
    assert_predicate t, :leap_week?
    assert_equal 4, t.quarter # the 0-based arithmetic field keeps its SPEC section 2 value
    assert_nil t.quarter_number
    assert_nil t.week_of_quarter
    assert_equal "leap Thursday 2026", t.words
    assert_equal "leap Thursday 2026", t.words(:season)
    assert_equal "Thursday · leap week", t.words(:display)
    assert_equal "the 53rd Thursday of 2026", t.words(:year)
    assert_equal [2026, 367], E::Words.parse("leap Thursday 2026")
    assert_raises(E::ParseError) { E.parse_words("leap Thursday 2025") } # 2025 is short
  end

  def test_casual_season_names
    # "the first Thursday of Spring 2026 is 2026@094" (SPEC 3a)
    assert_equal "2026@094", E.parse_words("the 1st Thursday of Spring 2026").date
    assert_equal E.parse_words("the 11th Thursday of Fall 2026"), E.parse_words("the 11th Thursday of Autumn 2026")
    assert_equal "the 11th Thursday of Fall 2026", E.parse_words("the 11th Thursday of Autumn 2026").words(:season)
  end

  def test_parse_words_returns_the_start_of_the_day
    assert_equal E.parse("2026@346"), E.parse_words("the 11th Thursday of Q4 2026")
    assert_equal E.parse("-0001@000"), E.parse_words("-0001 day 000")
    assert_equal E.parse("12026@000"), E.parse_words("12026 day 000")
  end

  def test_parse_words_rejects_non_strings_and_bad_encodings
    assert_raises(E::ParseError) { E.parse_words(nil) }
    assert_raises(E::ParseError) { E.parse_words(:x) }
    assert_raises(E::ParseError) { E.parse_words("2026 day 346\n") }
    assert_raises(E::ParseError) { E.parse_words("2026 day 3\xff6".dup.force_encoding("UTF-8")) }
    assert_raises(E::ParseError) { E.parse_words("２０２６ day 346") } # non-ASCII digits
    assert_raises(E::ParseError) { E.parse_words("the 112th Thursday of 2026") }
    assert_raises(E::ParseError) { E.parse_words("the 53rd Monday of 2025") }
    assert_raises(E::ParseError) { E.parse_words("Thursday of week 53, 2025") }
    assert_raises(E::ParseError) { E.parse_words("the 21th Thursday of 2026") }
    assert_raises(E::ParseError) { E.parse_words("the 12nd Thursday of Q1 2026") }
    assert_equal [2026, 7 * 21 + 3], E::Words.parse("the 22nd Thursday of 2026")
  end

  def test_ordinal
    { 1 => "1st", 2 => "2nd", 3 => "3rd", 4 => "4th", 11 => "11th", 12 => "12th", 13 => "13th",
      20 => "20th", 21 => "21st", 22 => "22nd", 23 => "23rd", 53 => "53rd", 111 => "111th" }.each do |n, s|
      assert_equal s, E.ordinal(n)
    end
  end

  def test_words_argument_checking
    assert_raises(ArgumentError) { T.words(:fortnight) }
    assert_raises(RangeError) { E.words(2025, 364) } # 2025 has 364 days: 0..363
    assert_raises(RangeError) { E.words(2026, -1) }
    assert_raises(TypeError) { E.words(2026.0, 1) }
    assert_raises(TypeError) { E.labels(2026, 1.0) }
  end

  def test_recurrences
    assert_equal 346, E.nth_weekday_of_quarter(2026, 4, 11, 4)
    assert_equal 361, E.nth_weekday_of_quarter(2026, 4, -1, 5) # the last Friday is the 13th
    assert_equal E.nth_weekday_of_quarter(2026, 4, 13, 5), E.nth_weekday_of_quarter(2026, 4, -1, 5)
    # "every third Monday of the quarter" falls on 014, 105, 196, 287 every year
    [2025, 2026, 2027].each do |y|
      assert_equal [14, 105, 196, 287], (1..4).map { |q| E.nth_weekday_of_quarter(y, q, 3, 1) }
    end
    assert_equal 346, E.nth_weekday_of_year(2026, 50, 4)
    assert_equal 367, E.nth_weekday_of_year(2026, -1, 4)
    assert_equal 360, E.nth_weekday_of_year(2025, -1, 4)
    [[2026, 0, 13, 1], [2026, 5, 1, 1], [2026, 1, 0, 1], [2026, 1, 14, 1], [2026, 1, -14, 1],
     [2026, 1, 1, 0], [2026, 1, 1, 8]].each do |args|
      assert_raises(RangeError, args.inspect) { E.nth_weekday_of_quarter(*args) }
    end
    assert_raises(RangeError) { E.nth_weekday_of_year(2025, 53, 1) }
    assert_raises(RangeError) { E.nth_weekday_of_year(2025, -53, 1) }
    E.nth_weekday_of_year(2026, -53, 1) # a long year has 53
    assert_raises(TypeError) { E.nth_weekday_of_quarter(2026, 1, 1.0, 1) }
  end

  def test_next_quarterly
    # strictly after: from the very start of the third Monday of Q1, the next one is Q2's
    start = E.parse("2026@014")
    assert_equal E.parse("2026@105"), E.next_quarterly(start, 3, 1)
    assert_equal start, E.next_quarterly(start.plus_ns(-1), 3, 1)
    # across the year end, from inside the leap week
    assert_equal E.parse("2027@014"), E.next_quarterly(E.parse("2026@370.999"), 3, 1)
    # accepts a Time
    assert_equal E.parse("2026@105"), E.next_quarterly(Time.utc(2026, 1, 20), 3, 1)
    assert_raises(TypeError) { E.next_quarterly(0, 3, 1) }
  end
end
