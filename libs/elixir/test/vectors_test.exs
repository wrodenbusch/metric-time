defmodule EarthMetricTime.VectorsTest do
  use ExUnit.Case, async: true
  alias EarthMetricTime, as: E

  # The shared test suite, read from the repository (never copied).
  @vectors Path.expand("../../../vectors/vectors.json", __DIR__) |> File.read!() |> JSON.decode!()
  @day 86_400_000_000_000

  defp rows(key, expected) do
    list = Map.fetch!(@vectors, key)
    assert length(list) == expected, "number of #{key} cases"
    list
  end

  defp int(s), do: String.to_integer(s)

  test "instants: every row, field for field" do
    stats =
      for r <- rows("instants", 6576), reduce: %{datetime: 0, skipped: 0} do
        stats ->
          ns = int(r["unix_ns"])
          t = E.from_unix_ns!(ns)

          want = %{
            week_year: r["week_year"],
            day: r["day"],
            ns_of_day: int(r["ns_of_day"]),
            weekday: r["weekday"],
            week: r["week"],
            quarter: r["quarter"],
            leap_week: r["leap_week"],
            long_year: r["long_year"],
            mjd_day: r["mjd_day"]
          }

          assert E.fields(t) == want, "fields of #{ns}"

          single = %{
            week_year: E.week_year(t),
            day: E.day(t),
            ns_of_day: E.ns_of_day(t),
            weekday: E.weekday(t),
            week: E.week(t),
            quarter: E.quarter(t),
            leap_week: E.leap_week?(t),
            long_year: E.long_year?(t),
            mjd_day: E.mjd_day(t)
          }

          assert single == want, "accessors of #{ns}"
          assert E.unix_ns(t) == ns and E.unix_day(t) == r["mjd_day"] - 40_587

          got = %{
            "date" => E.date(t),
            "stamp3" => E.stamp(t, 3),
            "stamp5" => E.stamp(t),
            "stamp9" => E.stamp(t, 9),
            "restricted3" => E.restricted(t, 3),
            "url3" => E.url(t, 3),
            "short3" => E.short(t),
            "time3" => E.time(t),
            "time5" => E.time(t, 5),
            "clock3" => E.clock(t),
            "clock5" => E.clock(t, 5),
            "mjd0" => E.mjd(t, 0),
            "mjd3" => E.mjd(t, 3),
            "mjd5" => E.mjd(t)
          }

          assert got == Map.take(r, Map.keys(got)), "written forms of #{ns}"
          assert E.stamp(t, 0) == r["date"] and to_string(t) == r["stamp5"] and "#{t}" == r["stamp5"]

          # Every parseable form names an interval that contains the instant.
          for {key, p} <- [date: 0, stamp3: 3, stamp5: 5, stamp9: 9, restricted3: 3, mjd0: 0, mjd3: 3, mjd5: 5] do
            text = r[Atom.to_string(key)]
            diff = E.diff(t, E.parse!(text))
            assert diff >= 0 and diff * Integer.pow(10, p) < @day, "#{text} parses #{diff} ns early"
          end

          assert E.parse(r["url3"]) == {:error, :invalid_format}
          assert E.parse_url(r["url3"]) == E.parse(r["stamp3"])
          {:ok, tod} = E.parse_time(r["time5"])
          assert tod <= want.ns_of_day

          # Elixir's own calendar is an independent check where it can represent the instant.
          case E.to_datetime(t) do
            {:ok, dt} ->
              back = E.from_datetime(dt)
              lost = E.diff(t, back)
              assert lost >= 0 and lost < 1000, "DateTime round trip of #{ns}"
              assert E.to_datetime(back) == {:ok, dt}
              date = DateTime.to_date(dt)
              # Erlang's :calendar (which Date.day_of_week also uses) handles years from 0 on;
              # before OTP 28 it raises for earlier years, so it must not be called for them.
              # iso_week_number on the first days of year 0 looks at year -1, so start at 1.
              if date.year >= 1 do
                assert Date.day_of_week(date) - 1 == want.weekday
                {iso_year, iso_week} = :calendar.iso_week_number(Date.to_erl(date))
                assert({iso_year, iso_week} == {want.week_year, want.week + 1}, "ISO week of #{ns}")
              end

              assert E.from_datetime(DateTime.to_naive(dt)) == back
              assert E.from_datetime(date) == E.from_unix_ns!(E.unix_day(t) * @day)
              assert E.to_date(t) == {:ok, date}
              %{stats | datetime: stats.datetime + 1}

            {:error, :out_of_range} ->
              assert abs(want.week_year) >= 9999
              %{stats | skipped: stats.skipped + 1}
          end
      end

    IO.puts(
      "\ninstants: 6576 of 6576 rows pass field-for-field, 0 skipped; #{stats.datetime} round-tripped through " <>
        "DateTime/NaiveDateTime/Date and checked against :calendar, #{stats.skipped} outside DateTime's range"
    )

    assert stats.datetime + stats.skipped == 6576 and stats.datetime > 6000
  end

  test "parse_ok, parse_bad, parse_url_ok, time_ok, time_bad" do
    for c <- rows("parse_ok", 29) do
      assert E.parse(c["input"]) == {:ok, E.from_unix_ns!(int(c["unix_ns"]))}, c["input"]
      assert E.parse!(c["input"]).unix_ns == int(c["unix_ns"])
    end

    for s <- rows("parse_bad", 41) do
      assert {:error, reason} = E.parse(s)
      assert reason in [:invalid_format, :out_of_range], inspect(s)
      assert_raise ArgumentError, fn -> E.parse!(s) end
    end

    for c <- rows("parse_url_ok", 3) do
      assert E.parse_url(c["input"]) == {:ok, E.from_unix_ns!(int(c["unix_ns"]))}
    end

    for c <- rows("time_ok", 9), do: assert(E.parse_time(c["input"]) == {:ok, int(c["ns_of_day"])}, c["input"])
    for s <- rows("time_bad", 17), do: assert(E.parse_time(s) == {:error, :invalid_format}, inspect(s))
  end

  test "years and plus_years" do
    for c <- rows("years", 863) do
      y = c["week_year"]
      len = c["length"]
      assert {E.year_start(y), E.year_length(y), E.long_year?(y)} == {c["start_unix_day"], len, len == 371}
      first = E.new!(y, 0)
      assert {E.unix_day(first), E.weekday(first)} == {c["start_unix_day"], 0}
      last = E.new!(y, len - 1, @day - 1)
      assert {E.week_year(last), E.day(last), E.weekday(last)} == {y, len - 1, 6}
      assert E.new(y, len) == {:error, :out_of_range}
    end

    for c <- rows("plus_years", 9) do
      {y, d, n} = {c["week_year"], c["day"], c["years"]}
      assert E.plus_years({y, d}, n) == {:ok, {c["result_week_year"], c["result_day"], c["clamped"]}}

      if c["clamped"] do
        assert E.plus_years({y, d}, n, overflow: :error) == {:error, :no_such_day}
        assert E.plus_years(E.new!(y, d), n, overflow: :error) == {:error, :no_such_day}
      else
        assert E.plus_years({y, d}, n, overflow: :error) == {:ok, {c["result_week_year"], c["result_day"], false}}
      end

      {:ok, to} = E.plus_years(E.new!(y, d, 46_137_600_000_000), n)

      assert {E.week_year(to), E.day(to), E.ns_of_day(to)} ==
               {c["result_week_year"], c["result_day"], 46_137_600_000_000}
    end
  end

  test "durations, duration_ok, duration_bad" do
    for c <- rows("durations", 9) do
      ns = int(c["ns"])
      assert E.format_duration(ns) == c["d3"]
      assert E.format_duration(ns, :d, 6) == c["d6"]
      assert E.format_duration(ns, :md, 1) == c["md1"]
      assert E.format_duration(ns, :md, 0) == c["md0"]
      assert E.format_duration(ns, :ud, 0) == c["ud0"]
    end

    for c <- rows("duration_ok", 27), do: assert(E.parse_duration(c["input"]) == {:ok, int(c["ns"])}, c["input"])
    for s <- rows("duration_bad", 26), do: assert(E.parse_duration(s) == {:error, :invalid_format}, inspect(s))
  end

  test "duration_roundtrip: the smallest magnitude in the named interval" do
    for c <- rows("duration_roundtrip", 200) do
      ns = int(c["ns"])

      for {key, unit, p} <- [{"d18", :d, 18}, {"d14", :d, 14}, {"md15", :md, 15}, {"ud12", :ud, 12}, {"d6", :d, 6}] do
        text = c[key]
        want = int(c["parsed_" <> key])
        assert E.format_duration(ns, unit, p) == text
        assert E.parse_duration(text) == {:ok, want}, text
        again = E.format_duration(want, unit, p)
        assert again == text or "-" <> again == text
        if key != "d6", do: assert(want == ns, text)
      end
    end
  end

  test "roundtrip: the earliest nanosecond in the named interval" do
    for c <- rows("roundtrip", 407) do
      t = E.from_unix_ns!(int(c["unix_ns"]))

      for p <- [12, 14, 18] do
        want = E.from_unix_ns!(int(c["parsed#{p}"]))
        {stamp, mjd} = {c["stamp#{p}"], c["mjd#{p}"]}
        assert {E.stamp(t, p), E.mjd(t, p)} == {stamp, mjd}
        assert {E.parse(stamp), E.parse(mjd)} == {{:ok, want}, {:ok, want}}
        assert {E.stamp(want, p), E.mjd(want, p)} == {stamp, mjd}
        if p >= 14, do: assert(want == t)
      end

      assert E.time(t, 18) == c["time18"]
      assert E.parse_time(c["time18"]) == {:ok, E.ns_of_day(t)}
      # JSON and inspect round-trip exactly.
      assert t |> JSON.encode!() |> JSON.decode!() |> E.parse!() == t
      {back, []} = Code.eval_string("import EarthMetricTime.Sigil; " <> inspect(t))
      assert back == t
    end
  end

  test "spoken" do
    for c <- rows("spoken", 1000) do
      md = c["millidays"]
      assert E.spoken(md) == c["text"]
      t = E.from_unix_ns!(20_000 * @day + md * 86_400_000_000 + 86_399_999_999)
      assert {E.millidays(t), E.spoken(t)} == {md, c["text"]}
    end

    assert_raise ArgumentError, fn -> E.spoken(1000) end
    assert_raise ArgumentError, fn -> E.spoken(-1) end
  end

  # ---------- draft 6: labels, dates in words, recurrences ----------

  @styles [day: "day", quarter: "quarter", season: "season", year: "year", week: "week", display: "display"]

  test "words: labels, every style, and reading every style back" do
    for r <- rows("words", 377) do
      {:ok, {y, d}} = E.parse_words(r["day"])
      assert y == r["week_year"], r["day"]

      want_labels =
        Map.new(
          ~w(iso_week iso_weekday quarter_number week_of_quarter weekday_name leap_week)a,
          &{&1, r[Atom.to_string(&1)]}
        )

      assert Map.drop(E.labels({y, d}), [:moon, :day_of_moon]) == want_labels, r["day"]
      t = E.new!(y, d, 46_137_600_000_000)
      assert Map.drop(E.labels(t), [:moon, :day_of_moon]) == want_labels

      assert {E.iso_week(t), E.iso_weekday(t), E.quarter_number(t), E.week_of_quarter(t), E.weekday_name(t),
              E.leap_week?(t)} ==
               {r["iso_week"], r["iso_weekday"], r["quarter_number"], r["week_of_quarter"], r["weekday_name"],
                r["leap_week"]}

      for {style, key} <- @styles do
        assert E.words({y, d}, style) == r[key], "#{key} of #{r["day"]}"
        assert E.words(t, style) == r[key]
        if style != :display, do: assert(E.parse_words(r[key]) == {:ok, {y, d}}, r[key])
      end

      assert E.words(t) == r["quarter"]

      if String.contains?(r["season"], "Fall") do
        assert E.parse_words(String.replace(r["season"], "Fall", "Autumn")) == {:ok, {y, d}}
      end
    end
  end

  test "words_bad: strict reading rejects every one" do
    for s <- rows("words_bad", 17) do
      assert {:error, reason} = E.parse_words(s)
      assert reason in [:invalid_format, :out_of_range], inspect(s)
      assert_raise ArgumentError, fn -> E.parse_words!(s) end
    end
  end

  test "recur_quarter and recur_year" do
    for c <- rows("recur_quarter", 60) do
      args = [c["week_year"], c["quarter_number"], c["n"], c["iso_weekday"]]
      assert apply(E, :nth_weekday_of_quarter, args) == {:ok, c["day"]}, inspect(c)
      assert apply(E, :nth_weekday_of_quarter!, args) == c["day"]
    end

    for c <- rows("recur_year", 25) do
      args = [c["week_year"], c["n"], c["iso_weekday"]]
      assert apply(E, :nth_weekday_of_year, args) == {:ok, c["day"]}, inspect(c)
      assert apply(E, :nth_weekday_of_year!, args) == c["day"]
    end

    # Outside the domain (the reference raises ValueError).
    for args <- [
          [2026, 0, 1, 1],
          [2026, 5, 1, 1],
          [2026, 1, 0, 1],
          [2026, 1, 14, 1],
          [2026, 1, -14, 1],
          [2026, 1, 1, 0],
          [2026, 1, 1, 8]
        ] do
      assert apply(E, :nth_weekday_of_quarter, args) == {:error, :out_of_range}, inspect(args)
    end

    for args <- [[2025, 53, 4], [2025, -53, 4], [2026, 54, 4], [2026, 0, 4], [2026, 1, 8]] do
      assert apply(E, :nth_weekday_of_year, args) == {:error, :out_of_range}, inspect(args)
    end

    assert E.nth_weekday_of_year(2026, -53, 1) == {:ok, 0}
  end

  test "next_quarterly" do
    for c <- rows("next_quarterly", 60) do
      after_t = E.from_unix_ns!(int(c["after_unix_ns"]))
      want = E.from_unix_ns!(int(c["next_unix_ns"]))
      assert E.next_quarterly(after_t, c["n"], c["iso_weekday"]) == {:ok, want}, inspect(c)
      assert E.next_quarterly!(after_t, c["n"], c["iso_weekday"]) == want
    end
  end

  # ---------- draft 7: units of duration, durations in words, moons ----------

  test "spec version" do
    assert E.spec_version() == @vectors["spec_version"]
  end

  test "units: the five constants" do
    consts = %{
      "DAY" => E.day_ns(),
      "DECIDAY" => E.deciday_ns(),
      "CENTIDAY" => E.centiday_ns(),
      "MILLIDAY" => E.milliday_ns(),
      "MICRODAY" => E.microday_ns()
    }

    rows = rows("units", 5)

    assert Enum.map(rows, &{&1["name"], &1["symbol"], int(&1["ns"])}) ==
             Enum.map(E.units(), fn {name, sym, ns} ->
               {String.upcase(Atom.to_string(name)), Atom.to_string(sym), ns}
             end)

    for r <- rows, do: assert(consts[r["name"]] == int(r["ns"]), r["name"])
    assert E.add(E.from_unix_ns!(0), 2, :centiday).unix_ns == 2 * E.centiday_ns()
    assert E.add(E.from_unix_ns!(0), 1, :deciday).unix_ns == E.deciday_ns()
  end

  test "duration_units: formatting and parsing in dd and cd" do
    for c <- rows("duration_units", 52) do
      ns = int(c["ns"])

      for {key, unit, p} <- [
            {"dd0", :dd, 0},
            {"dd3", :dd, 3},
            {"dd13", :dd, 13},
            {"cd0", :cd, 0},
            {"cd2", :cd, 2},
            {"cd12", :cd, 12}
          ] do
        assert E.format_duration(ns, unit, p) == c[key], "#{key} of #{ns}"
        assert E.parse_duration(c[key]) == {:ok, int(c["parsed_" <> key])}, c[key]
      end
    end
  end

  test "duration_words: every unit, style and precision" do
    for c <- rows("duration_words", 50) do
      ns = int(c["ns"])
      keys = Map.keys(c) -- ["ns"]
      assert length(keys) == 14

      for key <- keys do
        opts =
          case Regex.run(~r/\A(short|formal)_(d|dd|cd|md|ud)([0-9]+)\z/, key) do
            [_, style, unit, p] ->
              [style: String.to_existing_atom(style), unit: String.to_existing_atom(unit), precision: int(p)]

            nil ->
              ["auto", style] = String.split(key, "_")
              [style: String.to_existing_atom(style)]
          end

        text = c[key]
        assert E.duration_words(ns, opts) == text, "#{key} of #{ns}"
        # Reading it back gives what parse_duration gives for the same digits and unit.
        [num, _] = String.split(text, " ")
        sym = if opts[:unit], do: Atom.to_string(opts[:unit]), else: nil

        if sym do
          assert E.parse_duration_words(text) == E.parse_duration(num <> sym), text
        else
          assert {:ok, _} = E.parse_duration_words(text)
        end
      end
    end
  end

  test "duration_words_ok and duration_words_bad" do
    for c <- rows("duration_words_ok", 19) do
      assert E.parse_duration_words(c["input"]) == {:ok, int(c["ns"])}, c["input"]
      assert E.parse_duration_words!(c["input"]) == int(c["ns"])
    end

    for s <- rows("duration_words_bad", 24) do
      assert E.parse_duration_words(s) == {:error, :invalid_format}, inspect(s)
      assert_raise ArgumentError, fn -> E.parse_duration_words!(s) end
    end
  end

  test "moons and moons_bad" do
    for r <- rows("moons", 377) do
      {y, d} = {r["week_year"], r["day"]}
      l = E.labels({y, d})
      assert {l.moon, l.day_of_moon} == {r["moon"], r["day_of_moon"]}, "#{y}@#{d}"
      t = E.new!(y, d, 1)
      assert {E.moon(t), E.day_of_moon(t)} == {r["moon"], r["day_of_moon"]}
      assert E.words({y, d}, :moon) == r["words"]
      assert E.words(t, :moon) == r["words"]
      assert E.parse_words(r["words"]) == {:ok, {y, d}}, r["words"]
    end

    for s <- rows("moons_bad", 14) do
      assert {:error, reason} = E.parse_words(s)
      assert reason in [:invalid_format, :out_of_range], inspect(s)
    end
  end
end
