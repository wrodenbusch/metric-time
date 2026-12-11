defmodule EarthMetricTimeTest do
  use ExUnit.Case, async: true
  import EarthMetricTime.Sigil
  alias EarthMetricTime, as: E

  doctest EarthMetricTime
  doctest EarthMetricTime.Sigil

  @day 86_400_000_000_000

  test "arithmetic, ordering and ranges" do
    t = ~E[2026@346.534]
    assert t.unix_ns == 1_796_906_937_600_000_000
    assert to_string(E.add(t, 466, :milliday)) == "2026@347.00000"
    assert E.stamp(E.add(t, -535, :milliday), 3) == "2026@345.999"
    assert E.stamp(E.add(t, 25, :day), 3) == "2027@000.534"
    assert E.weekday(E.add(t, -1, :week)) == E.weekday(t)
    assert E.diff(E.add(t, 1, :day), t) == @day
    assert E.compare(t, E.add(t, 1)) == :lt and E.compare(t, t) == :eq and E.compare(E.add(t, 1), t) == :gt
    assert Enum.sort([E.add(t, 1, :day), t, E.add(t, -1)], E) == [E.add(t, -1), t, E.add(t, 1, :day)]
    assert Enum.max([t, E.add(t, 1)], E) == E.add(t, 1)
    assert t == ~E[mjd61384.534] and t == ~E[2026emt346.534]
    assert_raise ArgumentError, fn -> E.add(E.max(), 1) end
    assert_raise ArgumentError, fn -> E.add(E.min(), -1) end
    assert {E.week_year(E.min()), E.day(E.min()), E.week_year(E.max())} == {-999_999_999, 0, 999_999_999}
    assert E.stamp(E.max(), 18) == "999999999@363.999999999999988425"
    assert E.parse("999999999@363.999999999999999999") == {:ok, E.max()}
    assert E.diff(E.max(), E.min()) == 63_113_903_968_550_399_999_999_999

    for bad <- ["1000000000@000", "-1000000000@000", "mjd9999999999999999999", "mjd400000000000", "mjd-400000000000"] do
      assert E.parse(bad) == {:error, :out_of_range}
    end

    assert E.from_unix_ns(E.max().unix_ns + 1) == {:error, :out_of_range}
    assert_raise ArgumentError, fn -> E.stamp(t, 19) end
    assert_raise ArgumentError, fn -> E.time(t, 2) end
    assert_raise ArgumentError, fn -> E.clock(t, 0) end
    assert_raise FunctionClauseError, fn -> apply(E, :parse, [:not_a_string]) end
    assert Enum.count(2000..2399, &E.long_year?/1) == 71
    assert E.diff(E.now(), t) > -400 * @day
  end

  test "the week-year is not the Gregorian year; conversions go through the instant" do
    ny = E.from_datetime(~U[2027-01-01 00:00:00Z])
    assert {E.date(ny), E.week_year(ny), E.leap_week?(ny), E.quarter(ny), E.week(ny)} == {"2026@368", 2026, true, 4, 52}
    assert E.date(E.from_datetime(~D[2027-01-01])) == "2026@368"
    assert E.date(E.from_datetime(~N[2027-01-01 00:00:00])) == "2026@368"
    {:ok, clamped} = E.plus_years(ny, 1)
    assert E.date(clamped) == "2027@363"
    assert E.plus_years(ny, 1, overflow: :error) == {:error, :no_such_day}
    assert E.plus_years(ny, 2_000_000_000) == {:error, :out_of_range}

    t = ~E[2026@346.534]
    assert E.to_datetime(t) == {:ok, ~U[2026-12-10 12:48:57.600000Z]}
    assert E.to_naive(t) == {:ok, ~N[2026-12-10 12:48:57.600000]}
    assert E.to_date(t) == {:ok, ~D[2026-12-10]}
    # A DateTime in another zone is the same instant.
    tokyo = %DateTime{
      ~U[2026-12-10 12:48:57.600000Z]
      | hour: 21,
        utc_offset: 32_400,
        time_zone: "Asia/Tokyo",
        zone_abbr: "JST"
    }

    assert E.from_datetime(tokyo) == t
    # Flooring, not truncation, before 1970.
    assert E.to_datetime(E.from_unix_ns!(-1)) == {:ok, ~U[1969-12-31 23:59:59.999999Z]}
    assert E.to_datetime(E.max()) == {:error, :out_of_range}
    assert_raise ArgumentError, fn -> E.to_datetime!(E.max()) end
  end

  test "sigil, inspect, String.Chars and JSON" do
    t = ~E[2026@346.534]
    assert inspect(t) == "~E[2026@346.534]"
    assert inspect(~E[2026@346]) == "~E[2026@346]"
    # Regression: inspect printed all 18 digits (~E[2026@346.534000000000011574]); the
    # shortest stamp that parses back to the same nanosecond has 14.
    assert inspect(E.add(t, 1)) == "~E[2026@346.53400000000001]"
    assert E.parse!("2026@346.53400000000001") == E.add(t, 1)
    assert inspect(~E[-0044@100.25]) == "~E[-0044@100.25]"
    assert "#{t}" == "2026@346.53400"
    assert JSON.encode!(%{at: t}) == ~s({"at":"2026@346.534000000000000000"})
    assert_raise ArgumentError, fn -> Code.eval_string("import EarthMetricTime.Sigil; ~E[2025@364]") end
  end

  test "properties: format, parse, round trip at every precision" do
    :rand.seed(:exsss, {2026, 12, 10})
    span = E.max().unix_ns - E.min().unix_ns + 1

    for _ <- 1..30_000 do
      ns =
        case :rand.uniform(4) do
          1 -> 1_700_000_000_000_000_000 + :rand.uniform(200_000_000_000_000_000)
          2 -> -219_000_000_000_000_000_000 + :rand.uniform(780_000_000_000_000_000_000)
          3 -> Enum.random([0, -40_587 * @day]) + :rand.uniform(6 * @day) - 3 * @day
          4 -> E.min().unix_ns + :rand.uniform(span) - 1
        end

      ns =
        case :rand.uniform(5) do
          1 -> Integer.floor_div(ns, @day) * @day
          2 -> Integer.floor_div(ns, @day) * @day + @day - 1
          3 -> Integer.floor_div(ns, 1_000_000_000) * 1_000_000_000
          _ -> ns
        end

      t = E.from_unix_ns!(ns |> Kernel.max(E.min().unix_ns) |> Kernel.min(E.max().unix_ns))
      p = :rand.uniform(19) - 1
      pow = Integer.pow(10, p)

      for {fun, text} <- [{&E.stamp/2, E.stamp(t, p)}, {&E.restricted/2, E.restricted(t, p)}, {&E.mjd/2, E.mjd(t, p)}] do
        {:ok, back} = E.parse(text)
        diff = E.diff(t, back)
        assert diff >= 0 and diff * pow < @day, "#{text} parses #{diff} ns early"
        if p >= 14, do: assert(diff == 0, text)
        assert fun.(back, p) == text
      end

      assert E.stamp?(E.stamp(t, p))
      refute E.stamp?(E.restricted(t, p)) or E.stamp?(E.short(t, p)) or E.stamp?(E.mjd(t, p))
      assert E.parse_url(E.url(t, p)) == E.parse(E.stamp(t, p))

      if p >= 3 do
        {:ok, back} = E.parse_time(E.time(t, p))
        assert back <= E.ns_of_day(t) and (p < 14 or back == E.ns_of_day(t))
      end

      assert E.new(E.week_year(t), E.day(t), E.ns_of_day(t)) == {:ok, t}
      {back, []} = Code.eval_string("import EarthMetricTime.Sigil; " <> inspect(t))
      assert back == t
    end
  end

  # SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
  test "interoperability guards" do
    for s <- ["2026@346.534", "2026@046.534", "2026@100.5"] do
      assert E.stamp?(s)
      # Elixir's own URI parser reads a stamp after "//" as userinfo and host.
      assert %URI{userinfo: "2026"} = URI.parse("http://#{s}/")
    end

    for s <- [
          "user@example.com",
          "2026@example.com",
          "a@b",
          "@346.534",
          "2026emt346.534",
          "2025@364",
          "",
          "2026@346.534 ",
          nil,
          5
        ] do
      refute E.stamp?(s)
    end

    t = ~E[2026@046.534]
    assert E.url(t, 3) == URI.encode_www_form(E.stamp(t, 3))
    uri = URI.parse("https://earthmetrictime.org/at/#{E.url(t, 3)}?t=#{E.url(t, 3)}")

    assert {uri.userinfo, uri.host, URI.decode(uri.path), URI.decode_query(uri.query)} ==
             {nil, "earthmetrictime.org", "/at/2026@046.534", %{"t" => "2026@046.534"}}

    assert E.parse_url(E.url(t, 3)) == {:ok, t}
    assert E.parse(<<"2026@346.5", 0xFF>>) == {:error, :invalid_format}
  end

  # Regressions for the pre-release review (research/reviews/elixir.md).

  test "plus_years: instants and {week_year, day} dates are separate, options are checked" do
    t = E.parse!("2026@368.5")
    # The old 4-argument form silently ignored its last argument on an instant.
    assert_raise ArgumentError, fn -> E.plus_years(t, 1, overflow: :whatever) end
    assert_raise ArgumentError, fn -> E.plus_years(t, 1, overfow: :error) end
    assert_raise ArgumentError, fn -> E.plus_years(t, 1, :error) end
    assert_raise UndefinedFunctionError, fn -> apply(E, :plus_years, [t, 1, :error, :whatever]) end
    assert E.plus_years({2026, 368}, 1, overflow: :error) == {:error, :no_such_day}
    # Out-of-range week-years raised FunctionClauseError; they are now an error tuple.
    assert E.plus_years({2_000_000_000, 0}, 1) == {:error, :out_of_range}
    assert E.plus_years({999_999_999, 0}, 1) == {:error, :out_of_range}
    assert E.plus_years({2025, 364}, 1) == {:error, :out_of_range}
  end

  test "year functions raise ArgumentError, not FunctionClauseError, outside the range" do
    for f <- [&E.year_start/1, &E.year_length/1, &E.long_year?/1], y <- [1_000_000_000, -1_000_000_000, 2026.0] do
      assert_raise ArgumentError, ~r/week-year must be an integer/, fn -> f.(y) end
    end
  end

  test "min and max are both documented" do
    {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(EarthMetricTime)

    for name <- [:min, :max] do
      assert [{_, _, _, %{"en" => doc}, _}] = for({{:function, ^name, 0}, _, _, _, _} = d <- docs, do: d)
      assert doc =~ "representable"
    end
  end

  test "labels count from 1; the leap week has no quarter" do
    t = E.parse!("2026@346.534")

    assert {E.iso_week(t), E.iso_weekday(t), E.quarter_number(t), E.week_of_quarter(t), E.weekday_name(t)} ==
             {50, 4, 4, 11, "Thursday"}

    assert {E.week(t), E.weekday(t), E.quarter(t)} == {49, 3, 3}
    leap = E.parse!("2026@367")
    assert {E.quarter_number(leap), E.week_of_quarter(leap), E.labels(leap).leap_week} == {nil, nil, true}
    assert_raise ArgumentError, fn -> E.labels({2025, 364}) end
    assert_raise ArgumentError, fn -> apply(E, :words, [{2026, 346}, :fortnight]) end
    assert E.words(E.parse!("2026@094"), :season) == "the 1st Thursday of Spring 2026"
    assert E.parse_words("the 11th Thursday of Autumn 2026") == {:ok, {2026, 346}}
    assert_raise ArgumentError, fn -> E.parse_words!("the 11st Thursday of Q4 2026") end
    assert E.next_quarterly(t, 0, 1) == {:error, :out_of_range}
    assert E.next_quarterly(E.max(), 1, 1) == {:error, :out_of_range}
  end

  test "duration_words rejects unknown options, styles and units" do
    assert_raise ArgumentError, fn -> E.duration_words(1, styel: :short) end
    assert_raise ArgumentError, fn -> E.duration_words(1, style: :casual) end
    assert_raise ArgumentError, fn -> E.duration_words(1, unit: :h) end
    assert E.duration_words(-E.day_ns(), style: :formal) == "-1 day"
    assert E.parse_words("moon 14, day 1, 2026") == {:error, :out_of_range}
    assert E.words({2026, 367}, :moon) == "leap Thursday 2026"
  end
end
