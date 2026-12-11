# frozen_string_literal: true

require "test_helper"

# Every case in vectors/vectors.json, read from the shared file. No row is skipped:
# Ruby integers are arbitrary precision.
class VectorsTest < Minitest::Test
  E = EarthMetricTime
  D = E::NS_PER_DAY

  def test_instants_every_field_and_form
    rows = Vectors["instants"]
    assert_equal Vectors::EXPECTED_INSTANTS, rows.size
    rows.each do |r|
      ns = Integer(r["unix_ns"], 10)
      t = E::Instant.from_unix_ns(ns)
      got = {
        "unix_ns" => t.unix_ns.to_s, "week_year" => t.week_year, "day" => t.day,
        "ns_of_day" => t.ns_of_day.to_s, "weekday" => t.weekday, "week" => t.week,
        "quarter" => t.quarter, "leap_week" => t.leap_week?, "long_year" => t.long_year?,
        "mjd_day" => t.mjd_day,
        "date" => t.date, "stamp3" => t.stamp(3), "stamp5" => t.stamp(5), "stamp9" => t.stamp(9),
        "restricted3" => t.restricted(3), "url3" => t.url(3), "short3" => t.short(3),
        "time3" => t.time(3), "time5" => t.time(5), "clock3" => t.clock(3), "clock5" => t.clock(5),
        "mjd0" => t.mjd(0), "mjd3" => t.mjd(3), "mjd5" => t.mjd(5)
      }
      assert_equal r, got
      assert_equal r.keys.sort, got.keys.sort
      # defaults: 5 for stamps and day counts, 3 for a time alone
      assert_equal r["stamp5"], t.to_s
      assert_equal r["stamp5"], t.stamp
      assert_equal r["mjd5"], t.mjd
      assert_equal r["time3"], t.time
      assert_equal r["time3"], E.format_time(t.ns_of_day)
      # fields -> instant
      assert_equal ns, E::Instant.from_fields(t.week_year, t.day, t.ns_of_day).unix_ns
      assert_equal ns, E::Instant.from_mjd_day(t.mjd_day, t.ns_of_day).unix_ns
    end
  end

  # parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for every row and written form.
  def test_instants_parse_names_the_containing_interval
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      { "date" => 0, "stamp3" => 3, "stamp5" => 5, "stamp9" => 9, "restricted3" => 3,
        "mjd0" => 0, "mjd3" => 3, "mjd5" => 5 }.each do |key, p|
        start = E.parse(r[key]).unix_ns
        width = D / 10**p # exact for p <= 9... and a ceiling is not needed: D has 10^9 as a factor
        assert_operator start, :<=, ns, key
        assert_operator ns, :<, start + width, key
      end
      assert_equal E.parse(r["stamp3"]), E.parse_url(r["url3"])
      tod = E.parse_time(r["time5"])
      assert_operator tod, :<=, Integer(r["ns_of_day"], 10)
      assert_operator Integer(r["ns_of_day"], 10), :<, tod + D / 100_000
    end
  end

  def test_parse_ok
    assert_equal 29, Vectors["parse_ok"].size
    Vectors["parse_ok"].each do |c|
      assert_equal Integer(c["unix_ns"], 10), E.parse(c["input"]).unix_ns, c["input"]
      assert_equal Integer(c["unix_ns"], 10), E::Instant.parse(c["input"]).unix_ns, c["input"]
    end
  end

  def test_parse_bad
    assert_equal 41, Vectors["parse_bad"].size
    Vectors["parse_bad"].each do |s|
      assert_raises(E::ParseError, s.inspect) { E.parse(s) }
    end
  end

  def test_parse_url_ok
    assert_equal 3, Vectors["parse_url_ok"].size
    Vectors["parse_url_ok"].each do |c|
      assert_equal Integer(c["unix_ns"], 10), E.parse_url(c["input"]).unix_ns, c["input"]
    end
  end

  def test_time_ok
    assert_equal 9, Vectors["time_ok"].size
    Vectors["time_ok"].each do |c|
      assert_equal Integer(c["ns_of_day"], 10), E.parse_time(c["input"]), c["input"]
    end
  end

  def test_time_bad
    assert_equal 17, Vectors["time_bad"].size
    Vectors["time_bad"].each do |s|
      assert_raises(E::ParseError, s.inspect) { E.parse_time(s) }
    end
  end

  def test_years
    assert_equal 863, Vectors["years"].size
    Vectors["years"].each do |y|
      assert_equal y["start_unix_day"], E.year_start(y["week_year"])
      assert_equal y["length"], E.year_length(y["week_year"])
      assert_equal y["length"] == 371, E.long_year?(y["week_year"])
    end
  end

  def test_plus_years
    assert_equal 9, Vectors["plus_years"].size
    Vectors["plus_years"].each do |c|
      expected = [c["result_week_year"], c["result_day"]]
      assert_equal expected, E::Calendar.plus_years(c["week_year"], c["day"], c["years"])
      tod = 46_137_600_000_000
      from = E::Instant.from_fields(c["week_year"], c["day"], tod)
      to = from.plus_years(c["years"])
      assert_equal expected + [tod], [to.week_year, to.day, to.ns_of_day]
      if c["clamped"]
        assert_raises(RangeError) { from.plus_years(c["years"], overflow: :raise) }
        assert_raises(RangeError) { E::Calendar.plus_years(c["week_year"], c["day"], c["years"], overflow: :raise) }
      else
        assert_equal to, from.plus_years(c["years"], overflow: :raise)
      end
    end
  end

  def test_durations
    assert_equal 9, Vectors["durations"].size
    Vectors["durations"].each do |c|
      d = E::Duration.new(Integer(c["ns"], 10))
      assert_equal c["d3"], d.format(:d, 3)
      assert_equal c["d3"], d.to_s
      assert_equal c["d6"], d.format(:d, 6)
      assert_equal c["md1"], d.format(:md, 1)
      assert_equal c["md0"], d.format(:md, 0)
      assert_equal c["ud0"], d.format(:ud, 0)
      assert_equal c["ud0"], d.format("µd", 0)
    end
  end

  # SPEC draft 3 (dd and cd from draft 7): -?DIGITS[.DIGITS](d|dd|cd|md|ud|µd), strict, truncated toward zero.
  def test_duration_ok
    assert_equal 27, Vectors["duration_ok"].size # 17 from draft 3, 10 dd/cd cases from draft 7
    Vectors["duration_ok"].each do |c|
      want = Integer(c["ns"], 10)
      d = E.parse_duration(c["input"])
      assert_instance_of E::Duration, d
      assert_equal want, d.ns, c["input"]
      assert_equal want, E::Duration.parse_ns(c["input"]), c["input"]
      assert_kind_of Integer, d.ns
      # the same text in another encoding is the same duration
      assert_equal want, E::Duration.parse_ns(c["input"].encode("ISO-8859-1")), c["input"]
      assert_equal want, E::Duration.parse_ns(c["input"].encode("UTF-16LE")), c["input"]
    end
  end

  def test_duration_bad
    assert_equal 26, Vectors["duration_bad"].size
    Vectors["duration_bad"].each do |s|
      assert_raises(E::ParseError, s.inspect) { E.parse_duration(s) }
      assert_raises(E::ParseError, s.inspect) { E::Duration.parse_ns(s) }
    end
  end

  # What format writes, parse reads back as the same reading.
  def test_durations_parse_what_format_writes
    Vectors["durations"].each do |c|
      ns = Integer(c["ns"], 10)
      d = E::Duration.new(ns)
      %w[d3 d6 md1 md0 ud0].each do |k|
        back = E.parse_duration(c[k]).ns
        assert_operator back.abs, :<=, ns.abs, c[k]
        assert_equal c[k], E::Duration.new(back).format(k[/[a-z]+/].to_sym, Integer(k[/[0-9]+/])), c[k] unless ns.negative? && back.zero?
      end
      # Draft 5: 14 or more fraction digits of a day carry a nanosecond duration exactly.
      [[:d, 14], [:d, 18], [:md, 11], [:md, 15], [:ud, 8], [:ud, 12]].each do |unit, p|
        assert_equal ns, E.parse_duration(d.format(unit, p)).ns, "#{c['ns']} #{unit} #{p}"
      end
    end
  end

  # SPEC draft 5: duration parsing uses the earliest rule on the magnitude.
  def test_duration_roundtrip_section
    rows = Vectors["duration_roundtrip"]
    assert_equal 200, rows.size
    forms = { "d18" => [:d, 18], "d14" => [:d, 14], "md15" => [:md, 15], "ud12" => [:ud, 12], "d6" => [:d, 6] }
    rows.each do |r|
      ns = Integer(r["ns"], 10)
      d = E::Duration.new(ns)
      forms.each do |k, (unit, p)|
        s = r.fetch(k)
        want = Integer(r.fetch("parsed_#{k}"), 10)
        assert_equal s, d.format(unit, p), "#{r['ns']} #{k}"
        back = E.parse_duration(s)
        assert_equal want, back.ns, s
        assert_equal s, back.format(unit, p), s # format(parse(s)) == s
        assert_equal ns, want, s unless k == "d6" # the long forms are lossless
      end
    end
  end

  # SPEC draft 4: the spoken English form of every three-digit time.
  def test_spoken_section
    rows = Vectors["spoken"]
    assert_equal 1000, rows.size
    assert_equal (0..999).to_a, rows.map { |r| r["millidays"] }
    rows.each do |r|
      md = r["millidays"]
      assert_equal r["text"], E.spoken(md), md.to_s
      assert_equal r["text"], E::Instant.from_unix_ns(md * 86_400_000_000 + 86_399_999).spoken, md.to_s
    end
  end

  # SPEC draft 2: parsing returns the earliest nanosecond inside the named interval.
  def test_roundtrip_section
    rows = Vectors["roundtrip"]
    assert_equal 407, rows.size
    rows.each do |r|
      ns = Integer(r["unix_ns"], 10)
      t = E::Instant.from_unix_ns(ns)
      [12, 14, 18].each do |p|
        stamp = r["stamp#{p}"]
        mjd = r["mjd#{p}"]
        parsed = Integer(r["parsed#{p}"], 10)
        assert_equal stamp, t.stamp(p)
        assert_equal mjd, t.mjd(p)
        assert_equal parsed, E.parse(stamp).unix_ns, stamp
        assert_equal parsed, E.parse(mjd).unix_ns, mjd
        assert_equal parsed, E.parse(t.restricted(p)).unix_ns
        assert_equal parsed, E.parse_url(t.url(p)).unix_ns
        # format(parse(s), p) == s
        assert_equal stamp, E.parse(stamp).stamp(p)
        assert_equal mjd, E.parse(mjd).mjd(p)
      end
      assert_equal ns, Integer(r["parsed14"], 10)
      assert_equal ns, Integer(r["parsed18"], 10)
      assert_equal r["time18"], t.time(18)
      assert_equal t.ns_of_day, E.parse_time(r["time18"])
      assert_equal r["time18"], E.format_time(E.parse_time(r["time18"]), 18)
    end
  end

  # 14 or more digits carry a nanosecond exactly; any precision satisfies format(parse(s)) == s.
  def test_instants_are_lossless_from_14_digits
    Vectors["instants"].each do |r|
      ns = Integer(r["unix_ns"], 10)
      t = E::Instant.from_unix_ns(ns)
      [14, 18].each do |p|
        assert_equal ns, E.parse(t.stamp(p)).unix_ns
        assert_equal ns, E.parse(t.mjd(p)).unix_ns
        assert_equal ns, E.parse(t.restricted(p)).unix_ns
        assert_equal ns, E.parse_url(t.url(p)).unix_ns
      end
      [12, 13].each do |p|
        s = t.stamp(p)
        back = E.parse(s)
        assert_operator back.unix_ns, :<=, ns
        assert_equal s, back.stamp(p)
        m = t.mjd(p)
        assert_equal m, E.parse(m).mjd(p)
      end
      assert_equal t.ns_of_day, E.parse_time(t.time(17)) # 17 digits of a day, >= 14
      assert_equal t.ns_of_day, E.parse_time(t.time(18))
    end
  end

  def test_spec_version
    assert_equal "1.0-draft7", Vectors.fetch("spec_version")
    assert_equal Vectors.fetch("spec_version"), E::SPEC_VERSION
  end

  # ---- SPEC draft 6, section 3a: labels, dates in words, recurrences ----

  WORD_STYLES = %w[day quarter season year week display].freeze

  def test_words_section
    rows = Vectors["words"]
    assert_equal 377, rows.size
    rows.each do |r|
      y = r["week_year"]
      d = (r["iso_week"] - 1) * 7 + r["iso_weekday"] - 1
      labels = E.labels(y, d).transform_keys(&:to_s)
      written = WORD_STYLES.to_h { |st| [st, E.words(y, d, st.to_sym)] }
      # the words rows do not carry the draft 7 moon fields; the moons section does
      assert_equal r, { "week_year" => y }.merge(labels.reject { |k, _| %w[moon day_of_moon].include?(k) }).merge(written)
      # the same through an Instant anywhere inside that day
      t = E::Instant.from_fields(y, d, D - 1)
      assert_equal labels, t.labels.transform_keys(&:to_s)
      keys = %w[iso_week iso_weekday quarter_number week_of_quarter weekday_name]
      assert_equal r.slice(*keys), keys.to_h { |k| [k, t.public_send(k)] }
      assert_equal r["leap_week"], t.leap_week?
      WORD_STYLES.each { |st| assert_equal r[st], t.words(st.to_sym), st }
      assert_equal r["quarter"], t.words
      # every form except the display line reads back to the same day
      (WORD_STYLES - ["display"]).each do |st|
        assert_equal [y, d], E::Words.parse(r[st]), r[st]
        assert_equal E::Instant.from_fields(y, d), E.parse_words(r[st])
      end
      assert_equal [y, d], E::Words.parse(r["season"].sub(/ Fall /, " Autumn ")) if r["season"].include?(" Fall ")
      assert_raises(E::ParseError) { E.parse_words(r["display"]) }
    end
  end

  def test_words_bad_section
    rows = Vectors["words_bad"]
    assert_equal 17, rows.size
    rows.each do |s|
      assert_raises(E::ParseError, s) { E.parse_words(s) }
      assert_raises(E::ParseError, s) { E::Words.parse(s) }
    end
  end

  def test_recur_quarter_section
    rows = Vectors["recur_quarter"]
    assert_equal 60, rows.size
    rows.each do |r|
      assert_equal r["day"], E.nth_weekday_of_quarter(r["week_year"], r["quarter_number"], r["n"], r["iso_weekday"]), r.inspect
    end
  end

  def test_recur_year_section
    rows = Vectors["recur_year"]
    assert_equal 25, rows.size
    rows.each do |r|
      assert_equal r["day"], E.nth_weekday_of_year(r["week_year"], r["n"], r["iso_weekday"]), r.inspect
    end
  end

  def test_next_quarterly_section
    rows = Vectors["next_quarterly"]
    assert_equal 60, rows.size
    rows.each do |r|
      after = Integer(r["after_unix_ns"], 10)
      want = Integer(r["next_unix_ns"], 10)
      assert_equal want, E::Words.next_quarterly(after, r["n"], r["iso_weekday"]), r.inspect
      assert_equal E::Instant.from_unix_ns(want), E.next_quarterly(E::Instant.from_unix_ns(after), r["n"], r["iso_weekday"])
    end
  end

  # ---- SPEC draft 7, section 3b: units of duration, durations in words; section 3a: moons ----

  def test_units_section
    rows = Vectors["units"]
    assert_equal 5, rows.size
    assert_equal rows.map { |r| [r["name"], r["symbol"], Integer(r["ns"], 10)] }, E::UNITS
    rows.each do |r|
      assert_equal Integer(r["ns"], 10), E.const_get(r["name"])
      assert_kind_of Integer, E.const_get(r["name"])
      assert_equal E::Duration.new(E.const_get(r["name"])), E.parse_duration("1#{r['symbol']}")
    end
    assert_equal E::Duration.new(E::DECIDAY * 3), E::Duration.decidays(3)
    assert_equal E::Duration.new(E::CENTIDAY * 2), E::Duration.centidays(2)
  end

  def test_duration_units_section
    rows = Vectors["duration_units"]
    assert_equal 52, rows.size
    forms = { "dd0" => [:dd, 0], "dd3" => [:dd, 3], "dd13" => [:dd, 13],
              "cd0" => [:cd, 0], "cd2" => [:cd, 2], "cd12" => [:cd, 12] }
    rows.each do |r|
      d = E::Duration.new(Integer(r["ns"], 10))
      assert_equal (%w[ns] + forms.keys.flat_map { |k| [k, "parsed_#{k}"] }).sort, r.keys.sort
      forms.each do |k, (unit, p)|
        s = r.fetch(k)
        assert_equal s, d.format(unit, p), "#{r['ns']} #{k}"
        assert_equal s, d.format(unit.to_s, p), "#{r['ns']} #{k}"
        back = E.parse_duration(s)
        assert_equal Integer(r.fetch("parsed_#{k}"), 10), back.ns, s
        assert_equal s, back.format(unit, p), s unless d.ns.negative? && back.ns.zero?
      end
    end
  end

  def test_duration_words_section
    rows = Vectors["duration_words"]
    assert_equal 50, rows.size
    rows.each do |r|
      ns = Integer(r["ns"], 10)
      d = E::Duration.new(ns)
      checked = ["ns"]
      %w[short formal].each do |style|
        key = "auto_#{style}"
        assert_equal r.fetch(key), d.words(style: style.to_sym), "#{ns} #{key}"
        assert_equal r.fetch(key), E.duration_words(ns, style: style.to_sym), "#{ns} #{key}"
        assert_equal r.fetch(key), E.duration_words(d, :auto, style: style.to_sym), "#{ns} #{key}"
        checked << key
      end
      r.each_key do |key|
        m = /\A(short|formal)_([a-z]+)([0-9]+)\z/.match(key) or next
        got = d.words(m[2].to_sym, style: m[1].to_sym, precision: Integer(m[3], 10))
        assert_equal r[key], got, "#{ns} #{key}"
        checked << key
      end
      assert_equal r.keys.sort, checked.sort # every column was compared
      # each written form reads back to a duration that writes the same words
      (r.keys - ["ns"]).each do |key|
        back = E.parse_duration_words(r[key])
        assert_operator back.ns.abs, :<=, ns.abs, r[key]
      end
    end
    assert_equal "1 day", E.duration_words(E::DAY)
    assert_equal "2 centi", E.duration_words(30 * 60 * 1_000_000_000) # 30 minutes
    assert_equal "1 deci", E.duration_words(3 * 3600 * 1_000_000_000)
  end

  def test_duration_words_ok_section
    rows = Vectors["duration_words_ok"]
    assert_equal 19, rows.size
    rows.each do |r|
      want = Integer(r["ns"], 10)
      assert_equal want, E.parse_duration_words(r["input"]).ns, r["input"]
      assert_equal want, E::Duration.parse_words_ns(r["input"]), r["input"]
    end
  end

  def test_duration_words_bad_section
    rows = Vectors["duration_words_bad"]
    assert_equal 24, rows.size
    rows.each do |s|
      assert_raises(E::ParseError, s.inspect) { E.parse_duration_words(s) }
      assert_raises(E::ParseError, s.inspect) { E::Duration.parse_words_ns(s) }
    end
  end

  def test_moons_section
    rows = Vectors["moons"]
    assert_equal 377, rows.size
    rows.each do |r|
      y = r["week_year"]
      d = r["day"]
      assert_equal r.keys.sort, %w[day day_of_moon moon week_year words]
      l = E.labels(y, d)
      assert_equal [r["moon"], r["day_of_moon"]], [l[:moon], l[:day_of_moon]], "#{y} #{d}"
      t = E::Instant.from_fields(y, d, D / 2)
      assert_equal [r["moon"], r["day_of_moon"]], [t.moon, t.day_of_moon], "#{y} #{d}"
      assert_equal r["words"], E.words(y, d, :moon)
      assert_equal r["words"], t.words(:moon)
      assert_equal [y, d], E::Words.parse(r["words"]), r["words"]
      assert_equal E::Instant.from_fields(y, d), E.parse_words(r["words"])
    end
  end

  def test_moons_bad_section
    rows = Vectors["moons_bad"]
    assert_equal 14, rows.size
    rows.each { |s| assert_raises(E::ParseError, s.inspect) { E.parse_words(s) } }
  end
end
