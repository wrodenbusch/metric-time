defmodule EarthMetricTime do
  @moduledoc """
  Earth Metric Time (<https://earthmetrictime.org>): one decimal clock and one calendar
  for the whole Earth.

      2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
      534emt          the time of day alone

      iex> t = EarthMetricTime.parse!("2026@346.534")
      iex> to_string(t)
      "2026@346.53400"
      iex> {EarthMetricTime.stamp(t, 3), EarthMetricTime.time(t)}
      {"2026@346.534", "534emt"}
      iex> {EarthMetricTime.week_year(t), EarthMetricTime.day(t)}
      {2026, 346}
      iex> EarthMetricTime.words(t, :display)
      "Thursday · week 50 · Q4"
      iex> EarthMetricTime.words(t)
      "the 11th Thursday of Q4 2026"
      iex> EarthMetricTime.to_datetime!(t)
      ~U[2026-12-10 12:48:57.600000Z]

  ## `week_year` is not the Gregorian year

  The year of an EMT date is the ISO 8601 week-numbering year: 1 January 2027 is
  `2026@368`. The accessor is therefore `week_year/1` and nothing here is called plain
  `year`. Convert to and from other calendars through the instant, never by copying the
  year number.

  ## Day numbers count from 0, labels from 1

  A day number is a measurement (days elapsed), so `day/1` counts from 0. Weeks,
  weekdays and quarters are labels and, for display, count from 1 like every calendar's
  labels: `iso_week/1` (1-53, the ISO 8601 week), `iso_weekday/1` (1 = Monday),
  `quarter_number/1` (1-4) and `week_of_quarter/1` (1-13); the leap week (days 364-370)
  has no quarter. `labels/1` returns them all and `words/2` writes a date out in English.
  The 0-based `week/1`, `weekday/1` and `quarter/1` are kept for arithmetic.

  ## Representation

  A `%EarthMetricTime{}` holds `unix_ns`, the integer nanoseconds since the Unix epoch
  (POSIX time). Erlang integers are unbounded, so the arithmetic is exact with no
  special cases; the supported range is week-years -999,999,999 to 999,999,999. There is
  no floating point in the library. Fractions are truncated, never rounded, and every
  division is a floor division.

  ## A stamp is not an e-mail address

  `2026@346.534` has the shape of an e-mail address and of `user@host`. Check `stamp?/1`
  before classifying text as an address, host or mention; never auto-link a stamp; in a
  URL use `url/2` (`2026%40346.534`) in the path or query and never put a stamp directly
  after `//`.
  """

  import Integer, only: [floor_div: 2, mod: 2]

  @enforce_keys [:unix_ns]
  defstruct [:unix_ns]

  @typedoc "An instant: integer nanoseconds since 1970-01-01T00:00:00Z."
  @type t :: %__MODULE__{unix_ns: integer}

  @ns_per_day 86_400_000_000_000
  @mjd_unix_epoch 40_587
  @max_precision 18
  @min_week_year -999_999_999
  @max_week_year 999_999_999

  @doc "The length of every EMT day in nanoseconds: exactly 86 400 SI seconds."
  @spec ns_per_day() :: pos_integer
  def ns_per_day, do: @ns_per_day

  # ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------
  # Elixir's div/2 and rem/2 truncate toward zero; Integer.floor_div/2 and Integer.mod/2
  # are used everywhere instead.

  defp days_from_civil(y, m, d) do
    y = if m <= 2, do: y - 1, else: y
    era = floor_div(y, 400)
    yoe = y - era * 400
    doy = floor_div(153 * (m + if(m > 2, do: -3, else: 9)) + 2, 5) + d - 1
    doe = yoe * 365 + floor_div(yoe, 4) - floor_div(yoe, 100) + doy
    era * 146_097 + doe - 719_468
  end

  defp civil_year(unix_day) do
    z = unix_day + 719_468
    era = floor_div(z, 146_097)
    doe = z - era * 146_097
    yoe = floor_div(doe - floor_div(doe, 1460) + floor_div(doe, 36_524) - floor_div(doe, 146_096), 365)
    doy = doe - (365 * yoe + floor_div(yoe, 4) - floor_div(yoe, 100))
    mp = floor_div(5 * doy + 2, 153)
    # mp >= 10 is January or February
    yoe + era * 400 + if(mp >= 10, do: 1, else: 0)
  end

  # 0 = Monday; 1970-01-01 was a Thursday
  defp weekday_of_unix_day(unix_day), do: mod(unix_day + 3, 7)

  defp year_start_raw(week_year) do
    jan4 = days_from_civil(week_year, 1, 4)
    jan4 - weekday_of_unix_day(jan4)
  end

  defp year_length_raw(week_year), do: year_start_raw(week_year + 1) - year_start_raw(week_year)

  defguardp is_week_year(y) when is_integer(y) and y >= @min_week_year and y <= @max_week_year

  defp min_ns, do: year_start_raw(@min_week_year) * @ns_per_day
  defp max_ns, do: year_start_raw(@max_week_year + 1) * @ns_per_day - 1

  @doc """
  The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
  containing 4 January of that Gregorian year.
  """
  @spec year_start(integer) :: integer
  def year_start(week_year) when is_week_year(week_year), do: year_start_raw(week_year)
  def year_start(week_year), do: raise(ArgumentError, bad_week_year(week_year))

  @doc """
  The number of days in a week-year: 364, or 371 in a long year.

      iex> Enum.map(2025..2027, &EarthMetricTime.year_length/1)
      [364, 371, 364]
  """
  @spec year_length(integer) :: 364 | 371
  def year_length(week_year) when is_week_year(week_year), do: year_length_raw(week_year)
  def year_length(week_year), do: raise(ArgumentError, bad_week_year(week_year))

  @doc """
  Whether a week-year (an integer) or the week-year of an instant has a leap week (371
  days). 71 years in every 400 are long.
  """
  @spec long_year?(integer | t) :: boolean
  def long_year?(week_year) when is_week_year(week_year), do: year_length_raw(week_year) == 371
  def long_year?(%__MODULE__{} = t), do: year_length_raw(week_year(t)) == 371
  def long_year?(week_year), do: raise(ArgumentError, bad_week_year(week_year))

  defp bad_week_year(week_year),
    do: "week-year must be an integer from #{@min_week_year} to #{@max_week_year}, got: #{inspect(week_year)}"

  @doc """
  The same day number `n` week-years on.

  Given an instant it returns `{:ok, instant}` with the same time of day. Given a
  `{week_year, day}` date it returns `{:ok, {week_year, day, clamped?}}`.

  Option `overflow:` decides what happens to a leap-week day (364-370) that lands in a
  short year: `:clamp` (the default) makes it day 363, `:error` returns
  `{:error, :no_such_day}`. A date that does not exist, or a result outside week-years
  -999,999,999...999,999,999, is `{:error, :out_of_range}`. An unknown option raises
  `ArgumentError`.

      iex> {:ok, t} = EarthMetricTime.plus_years(EarthMetricTime.parse!("2026@368.5"), 6)
      iex> EarthMetricTime.stamp(t, 1)
      "2032@368.5"
      iex> EarthMetricTime.plus_years({2026, 370}, 1)
      {:ok, {2027, 363, true}}
      iex> EarthMetricTime.plus_years({2026, 370}, 1, overflow: :error)
      {:error, :no_such_day}
  """
  @spec plus_years(t, integer, keyword) :: {:ok, t} | {:error, :no_such_day | :out_of_range}
  @spec plus_years(date, integer, keyword) ::
          {:ok, {integer, non_neg_integer, boolean}} | {:error, :no_such_day | :out_of_range}
  def plus_years(instant_or_date, n, opts \\ [])

  def plus_years(%__MODULE__{} = t, n, opts) when is_integer(n) do
    f = fields(t)

    with {:ok, {y, d, _}} <- plus_years({f.week_year, f.day}, n, opts) do
      new(y, d, f.ns_of_day)
    end
  end

  def plus_years({week_year, day}, n, opts) when is_integer(week_year) and is_integer(day) and is_integer(n) do
    overflow = overflow_option(opts)
    y = week_year + n

    cond do
      not is_week_year(week_year) or day < 0 or day >= year_length_raw(week_year) -> {:error, :out_of_range}
      not is_week_year(y) -> {:error, :out_of_range}
      day < year_length_raw(y) -> {:ok, {y, day, false}}
      overflow == :clamp -> {:ok, {y, 363, true}}
      true -> {:error, :no_such_day}
    end
  end

  defp overflow_option(opts) when not is_list(opts),
    do: raise(ArgumentError, "expected options such as [overflow: :error], got: #{inspect(opts)}")

  defp overflow_option(opts) do
    case opts |> Keyword.validate!(overflow: :clamp) |> Keyword.fetch!(:overflow) do
      mode when mode in [:clamp, :error] -> mode
      mode -> raise ArgumentError, "overflow must be :clamp or :error, got: #{inspect(mode)}"
    end
  end

  # ---------- construction ----------

  @doc """
  Builds an instant from EMT fields. `day` counts from 0 and must exist in the week-year.

      iex> {:ok, t} = EarthMetricTime.new(2026, 346, 46_137_600_000_000)
      iex> EarthMetricTime.stamp(t, 3)
      "2026@346.534"
      iex> EarthMetricTime.new(2025, 364)
      {:error, :out_of_range}
  """
  @spec new(integer, integer, integer) :: {:ok, t} | {:error, :out_of_range}
  def new(week_year, day, ns_of_day \\ 0)

  def new(week_year, day, ns_of_day)
      when is_week_year(week_year) and is_integer(day) and is_integer(ns_of_day) and day >= 0 and ns_of_day >= 0 and
             ns_of_day < @ns_per_day do
    if day < year_length_raw(week_year) do
      {:ok, %__MODULE__{unix_ns: (year_start_raw(week_year) + day) * @ns_per_day + ns_of_day}}
    else
      {:error, :out_of_range}
    end
  end

  def new(week_year, day, ns_of_day) when is_integer(week_year) and is_integer(day) and is_integer(ns_of_day),
    do: {:error, :out_of_range}

  @doc "Like `new/3` but raises `ArgumentError`."
  @spec new!(integer, integer, integer) :: t
  def new!(week_year, day, ns_of_day \\ 0), do: bang(new(week_year, day, ns_of_day), {week_year, day, ns_of_day})

  @doc """
  From integer nanoseconds since the Unix epoch.

      iex> EarthMetricTime.from_unix_ns!(0) |> to_string()
      "1970@003.00000"
  """
  @spec from_unix_ns(integer) :: {:ok, t} | {:error, :out_of_range}
  def from_unix_ns(ns) when is_integer(ns) do
    if ns >= min_ns() and ns <= max_ns(), do: {:ok, %__MODULE__{unix_ns: ns}}, else: {:error, :out_of_range}
  end

  @doc "Like `from_unix_ns/1` but raises `ArgumentError`."
  @spec from_unix_ns!(integer) :: t
  def from_unix_ns!(ns), do: bang(from_unix_ns(ns), ns)

  @doc "The current instant from the system clock."
  @spec now() :: t
  def now, do: %__MODULE__{unix_ns: System.os_time(:nanosecond)}

  @doc "The earliest representable instant: the start of week-year -999,999,999."
  @spec min() :: t
  def min, do: %__MODULE__{unix_ns: min_ns()}
  @doc "The latest representable instant: the last nanosecond of week-year 999,999,999."
  @spec max() :: t
  def max, do: %__MODULE__{unix_ns: max_ns()}

  defp bang({:ok, value}, _input), do: value

  defp bang({:error, reason}, input),
    do: raise(ArgumentError, "invalid Earth Metric Time value #{inspect(input)}: #{reason}")

  # ---------- adapters: everything goes through the instant ----------

  @doc """
  From a `DateTime` (any time zone: only the instant is used), a `NaiveDateTime` (taken
  as UTC) or a `Date` (the start of that UTC day). Exact.

      iex> EarthMetricTime.from_datetime(~U[2027-01-01 00:00:00Z]) |> EarthMetricTime.date()
      "2026@368"
  """
  @spec from_datetime(DateTime.t() | NaiveDateTime.t() | Date.t()) :: t
  def from_datetime(%DateTime{} = dt), do: from_unix_ns!(DateTime.to_unix(dt, :nanosecond))
  def from_datetime(%NaiveDateTime{} = ndt), do: from_datetime(DateTime.from_naive!(ndt, "Etc/UTC"))
  def from_datetime(%Date{} = d), do: from_unix_ns!(Date.diff(d, ~D[1970-01-01]) * @ns_per_day)

  @doc """
  As a UTC `DateTime`, truncated (floored) to its microsecond resolution. Returns
  `{:error, :out_of_range}` beyond the years Elixir's calendar supports (-9999 to 9999).
  """
  @spec to_datetime(t) :: {:ok, DateTime.t()} | {:error, :out_of_range}
  def to_datetime(%__MODULE__{unix_ns: ns}) do
    case DateTime.from_unix(floor_div(ns, 1000), :microsecond) do
      {:ok, dt} -> {:ok, dt}
      {:error, _} -> {:error, :out_of_range}
    end
  end

  @doc "Like `to_datetime/1` but raises `ArgumentError`."
  @spec to_datetime!(t) :: DateTime.t()
  def to_datetime!(t), do: bang(to_datetime(t), t)

  @doc "As a `NaiveDateTime` in UTC; see `to_datetime/1`."
  @spec to_naive(t) :: {:ok, NaiveDateTime.t()} | {:error, :out_of_range}
  def to_naive(t), do: with({:ok, dt} <- to_datetime(t), do: {:ok, DateTime.to_naive(dt)})

  @doc "The UTC calendar `Date`; see `to_datetime/1`. Its year can differ from `week_year/1`."
  @spec to_date(t) :: {:ok, Date.t()} | {:error, :out_of_range}
  def to_date(t), do: with({:ok, dt} <- to_datetime(t), do: {:ok, DateTime.to_date(dt)})

  # ---------- fields ----------

  @doc "Integer nanoseconds since the Unix epoch."
  @spec unix_ns(t) :: integer
  def unix_ns(%__MODULE__{unix_ns: ns}), do: ns
  @doc "The day number counted from 1970-01-01 (negative before it)."
  @spec unix_day(t) :: integer
  def unix_day(%__MODULE__{unix_ns: ns}), do: floor_div(ns, @ns_per_day)
  @doc "Nanoseconds since the day began at 00:00 UTC."
  @spec ns_of_day(t) :: non_neg_integer
  def ns_of_day(%__MODULE__{unix_ns: ns}), do: mod(ns, @ns_per_day)
  @doc "The whole Modified Julian Date."
  @spec mjd_day(t) :: integer
  def mjd_day(t), do: unix_day(t) + @mjd_unix_epoch

  @doc "Day of the week counting from 0: 0 = Monday ... 6 = Sunday. For display use `iso_weekday/1` or `weekday_name/1`."
  @spec weekday(t) :: 0..6
  def weekday(t), do: weekday_of_unix_day(unix_day(t))
  @doc "The ISO 8601 week-numbering year. **Not** the Gregorian year."
  @spec week_year(t) :: integer
  def week_year(t), do: fields(t).week_year
  @doc "Day of the week-year, counting from 0 (0-363, or 0-370 in a long year)."
  @spec day(t) :: 0..370
  def day(t), do: fields(t).day
  @doc "Week of the week-year, counting from 0. For display use `iso_week/1` (`week + 1`)."
  @spec week(t) :: 0..52
  def week(t), do: fields(t).week

  @doc "The 91-day quarter counting from 0, 0-3; 4 means the leap week, which belongs to no quarter. For display use `quarter_number/1` (1-4)."
  @spec quarter(t) :: 0..4
  def quarter(t), do: fields(t).quarter
  @doc "Whether the instant falls in the leap week (days 364-370)."
  @spec leap_week?(t) :: boolean
  def leap_week?(t), do: fields(t).leap_week
  @doc "The thousandths of the day elapsed, 0-999, truncated."
  @spec millidays(t) :: 0..999
  def millidays(t), do: div(ns_of_day(t), div(@ns_per_day, 1000))

  @doc """
  Every field at once, as a map.

      iex> EarthMetricTime.fields(EarthMetricTime.parse!("2026@346.534"))
      %{week_year: 2026, day: 346, ns_of_day: 46_137_600_000_000, weekday: 3, week: 49, quarter: 3,
        leap_week: false, long_year: true, mjd_day: 61_384}
  """
  @typedoc "Every field of an instant; see `fields/1`."
  @type fields :: %{
          week_year: integer,
          day: 0..370,
          ns_of_day: non_neg_integer,
          weekday: 0..6,
          week: 0..52,
          quarter: 0..4,
          leap_week: boolean,
          long_year: boolean,
          mjd_day: integer
        }

  @spec fields(t) :: fields
  def fields(%__MODULE__{} = t) do
    unix_day = unix_day(t)
    wd = weekday_of_unix_day(unix_day)
    # the year of this week's Thursday
    wy = civil_year(unix_day - wd + 3)
    day = unix_day - year_start_raw(wy)

    %{
      week_year: wy,
      day: day,
      ns_of_day: ns_of_day(t),
      weekday: wd,
      week: div(day, 7),
      quarter: div(day, 91),
      leap_week: day >= 364,
      long_year: year_length_raw(wy) == 371,
      mjd_day: unix_day + @mjd_unix_epoch
    }
  end

  # ---------- display labels (SPEC section 3a: labels count from 1) ----------

  @weekdays ~w(Monday Tuesday Wednesday Thursday Friday Saturday Sunday)
  @seasons ~w(Winter Spring Summer Fall)

  @typedoc "A day of a week-year: `{week_year, day}`, the day counting from 0."
  @type date :: {integer, non_neg_integer}

  @typedoc "The 1-based display labels of a day (SPEC section 3a); see `labels/1`."
  @type labels :: %{
          iso_week: 1..53,
          iso_weekday: 1..7,
          quarter_number: 1..4 | nil,
          week_of_quarter: 1..13 | nil,
          weekday_name: String.t(),
          leap_week: boolean,
          moon: 1..13 | nil,
          day_of_moon: 1..28 | nil
        }

  @doc """
  The 1-based display labels of an instant's day, or of a `{week_year, day}` date.

  Days count from 0 because a day number is a measurement; weeks, weekdays and quarters
  are labels and count from 1, like every calendar's labels. `iso_week` is the ISO 8601
  week number and `iso_weekday` is 1 for Monday. The leap week (days 364-370) has no
  quarter, so its `quarter_number` and `week_of_quarter` are `nil`. The 0-based
  `week/1`, `weekday/1` and `quarter/1` remain for arithmetic.

  The optional four-week **moons** (draft 7) are also labels: `moon` is 1-13 and
  `day_of_moon` 1-28. Every moon begins on a Monday. The leap week belongs to no moon, so
  both are `nil` there. Quarters stay the primary division.

  Raises `ArgumentError` for a `{week_year, day}` that does not exist.

      iex> EarthMetricTime.labels(EarthMetricTime.parse!("2026@346.534"))
      %{iso_week: 50, iso_weekday: 4, quarter_number: 4, week_of_quarter: 11,
        weekday_name: "Thursday", leap_week: false, moon: 13, day_of_moon: 11}
      iex> EarthMetricTime.labels({2026, 367}).quarter_number
      nil
  """
  @spec labels(t | date) :: labels
  def labels(%__MODULE__{} = t), do: labels_of(day(t))
  def labels({week_year, day}), do: labels_of(check_date!(week_year, day))

  defp labels_of(day) do
    leap = day >= 364

    %{
      iso_week: div(day, 7) + 1,
      iso_weekday: rem(day, 7) + 1,
      quarter_number: if(leap, do: nil, else: div(day, 91) + 1),
      week_of_quarter: if(leap, do: nil, else: div(rem(day, 91), 7) + 1),
      weekday_name: Enum.at(@weekdays, rem(day, 7)),
      leap_week: leap,
      moon: if(leap, do: nil, else: div(day, 28) + 1),
      day_of_moon: if(leap, do: nil, else: rem(day, 28) + 1)
    }
  end

  defp check_date!(week_year, day) when is_week_year(week_year) and is_integer(day) and day >= 0 do
    if day < year_length_raw(week_year), do: day, else: raise(ArgumentError, no_such_day(week_year, day))
  end

  defp check_date!(week_year, day), do: raise(ArgumentError, no_such_day(week_year, day))

  defp no_such_day(week_year, day), do: "no day #{inspect(day)} in week-year #{inspect(week_year)}"

  @doc "The ISO 8601 week number, 1-53 (`week/1` + 1)."
  @spec iso_week(t) :: 1..53
  def iso_week(t), do: week(t) + 1

  @doc "The ISO weekday, 1 = Monday ... 7 = Sunday (`weekday/1` + 1)."
  @spec iso_weekday(t) :: 1..7
  def iso_weekday(t), do: weekday(t) + 1

  @doc "The quarter, 1-4, or `nil` in the leap week."
  @spec quarter_number(t) :: 1..4 | nil
  def quarter_number(t), do: labels(t).quarter_number

  @doc "The week of the quarter, 1-13, or `nil` in the leap week."
  @spec week_of_quarter(t) :: 1..13 | nil
  def week_of_quarter(t), do: labels(t).week_of_quarter

  @doc "The four-week moon, 1-13, or `nil` in the leap week (draft 7, optional)."
  @spec moon(t) :: 1..13 | nil
  def moon(t), do: labels(t).moon

  @doc "The day of the moon, 1-28, or `nil` in the leap week (draft 7, optional)."
  @spec day_of_moon(t) :: 1..28 | nil
  def day_of_moon(t), do: labels(t).day_of_moon

  @doc ~S'The English name of the weekday, `"Monday"` ... `"Sunday"`.'
  @spec weekday_name(t) :: String.t()
  def weekday_name(t), do: Enum.at(@weekdays, weekday(t))

  # ---------- dates in words (SPEC section 3a, English) ----------

  @doc """
  An English ordinal: `"1st"`, `"2nd"`, `"3rd"`, `"11th"`, `"21st"`.

      iex> Enum.map([1, 2, 3, 4, 11, 12, 13, 21, 22, 53], &EarthMetricTime.ordinal/1)
      ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "53rd"]
  """
  @spec ordinal(non_neg_integer) :: String.t()
  def ordinal(n) when is_integer(n) and n >= 0 do
    suffix =
      cond do
        rem(n, 100) in 10..20 -> "th"
        rem(n, 10) == 1 -> "st"
        rem(n, 10) == 2 -> "nd"
        rem(n, 10) == 3 -> "rd"
        true -> "th"
      end

    Integer.to_string(n) <> suffix
  end

  @word_styles [:day, :quarter, :season, :year, :week, :moon, :display]

  @doc """
  The day of an instant, or a `{week_year, day}` date, written out in English with the
  specification's exact wording. Styles:

  | Style | 2026@346 | in the leap week (2026@367) |
  |---|---|---|
  | `:day` | `"2026 day 346"` | `"2026 day 367"` |
  | `:quarter` (default) | `"the 11th Thursday of Q4 2026"` | `"leap Thursday 2026"` |
  | `:season` | `"the 11th Thursday of Fall 2026"` | `"leap Thursday 2026"` |
  | `:year` | `"the 50th Thursday of 2026"` | `"the 53rd Thursday of 2026"` |
  | `:week` | `"Thursday of week 50, 2026"` | `"Thursday of week 53, 2026"` |
  | `:moon` | `"moon 13, day 11, 2026"` | `"leap Thursday 2026"` |
  | `:display` | `"Thursday · week 50 · Q4"` | `"Thursday · leap week"` |

  Seasons name quarters for casual use (Q1 Winter ... Q4 Fall); use Q1-Q4 in contracts,
  schedules and software. Raises `ArgumentError` for an unknown style or a date that does
  not exist. `parse_words/1` reads every form back except `:display`.

      iex> t = EarthMetricTime.parse!("2026@346.534")
      iex> EarthMetricTime.words(t)
      "the 11th Thursday of Q4 2026"
      iex> EarthMetricTime.words(t, :display)
      "Thursday · week 50 · Q4"
      iex> EarthMetricTime.words({2026, 94}, :season)
      "the 1st Thursday of Spring 2026"
  """
  @spec words(t | date, :day | :quarter | :season | :year | :week | :moon | :display) :: String.t()
  def words(date, style \\ :quarter)

  def words(%__MODULE__{} = t, style), do: words({week_year(t), day(t)}, style)

  def words({week_year, day} = date, style) do
    unless style in @word_styles,
      do: raise(ArgumentError, "unknown style #{inspect(style)}, expected one of #{inspect(@word_styles)}")

    l = labels(date)
    {wd, y} = {l.weekday_name, year_text(week_year)}

    case {style, l.leap_week} do
      {:day, _} -> "#{y} day #{String.pad_leading(Integer.to_string(day), 3, "0")}"
      {:display, true} -> "#{wd} · leap week"
      {:display, false} -> "#{wd} · week #{l.iso_week} · Q#{l.quarter_number}"
      {s, true} when s in [:quarter, :season, :moon] -> "leap #{wd} #{y}"
      {:moon, false} -> "moon #{l.moon}, day #{l.day_of_moon}, #{y}"
      {:quarter, false} -> "the #{ordinal(l.week_of_quarter)} #{wd} of Q#{l.quarter_number} #{y}"
      {:season, false} -> "the #{ordinal(l.week_of_quarter)} #{wd} of #{Enum.at(@seasons, l.quarter_number - 1)} #{y}"
      {:year, _} -> "the #{ordinal(l.iso_week)} #{wd} of #{y}"
      {:week, _} -> "#{wd} of week #{l.iso_week}, #{y}"
    end
  end

  @w_year "(-?[0-9]{4,})"
  @w_wd "(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)"
  @w_ord "([1-9][0-9]?)(st|nd|rd|th)"
  @words_day_re Regex.compile!("\\A#{@w_year} day ([0-9]{3})\\z")
  @words_quarter_re Regex.compile!("\\Athe #{@w_ord} #{@w_wd} of Q([1-4]) #{@w_year}\\z")
  @words_season_re Regex.compile!("\\Athe #{@w_ord} #{@w_wd} of (Winter|Spring|Summer|Fall|Autumn) #{@w_year}\\z")
  @words_year_re Regex.compile!("\\Athe #{@w_ord} #{@w_wd} of #{@w_year}\\z")
  @words_week_re Regex.compile!("\\A#{@w_wd} of week ([1-9][0-9]?), #{@w_year}\\z")
  @words_moon_re Regex.compile!("\\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), #{@w_year}\\z")
  @words_leap_re Regex.compile!("\\Aleap #{@w_wd} #{@w_year}\\z")

  @doc """
  Strictly reads a date written by `words/2` (every style except `:display`) back into
  `{week_year, day}`. Casing and spacing must be exact and the ordinal suffix must be the
  right one for its number; `"Autumn"` is accepted as well as `"Fall"`. This is not a
  natural-language parser.

  Returns `{:error, :invalid_format}` for anything that is not one of those forms, and
  `{:error, :out_of_range}` for a well-formed date that does not exist (a 14th week of a
  quarter, a 14th moon or a 29th day of a moon, a leap week in a short year, a day beyond the year's end, or a week-year
  outside -999,999,999...999,999,999).

      iex> EarthMetricTime.parse_words("the 11th Thursday of Q4 2026")
      {:ok, {2026, 346}}
      iex> EarthMetricTime.parse_words("leap Thursday 2026")
      {:ok, {2026, 367}}
      iex> EarthMetricTime.parse_words("moon 13, day 11, 2026")
      {:ok, {2026, 346}}
      iex> EarthMetricTime.parse_words("the 11st Thursday of Q4 2026")
      {:error, :invalid_format}
      iex> EarthMetricTime.parse_words("leap Thursday 2025")
      {:error, :out_of_range}
  """
  @spec parse_words(String.t()) :: {:ok, date} | {:error, :invalid_format | :out_of_range}
  def parse_words(s) when is_binary(s) do
    cond do
      m = Regex.run(@words_day_re, s, capture: :all_but_first) ->
        [y, d] = m
        words_date(y, fn _ -> String.to_integer(d) end)

      m = Regex.run(@words_quarter_re, s, capture: :all_but_first) ->
        [n, suffix, wd, q, y] = m
        quarter_words(n, suffix, wd, String.to_integer(q) - 1, y)

      m = Regex.run(@words_season_re, s, capture: :all_but_first) ->
        [n, suffix, wd, season, y] = m
        q = if season == "Autumn", do: 3, else: Enum.find_index(@seasons, &(&1 == season))
        quarter_words(n, suffix, wd, q, y)

      m = Regex.run(@words_year_re, s, capture: :all_but_first) ->
        [n, suffix, wd, y] = m

        with {:ok, n} <- ordinal_number(n, suffix),
             do: words_date(y, fn _ -> (n - 1) * 7 + weekday_index(wd) end)

      m = Regex.run(@words_week_re, s, capture: :all_but_first) ->
        [wd, w, y] = m
        words_date(y, fn _ -> (String.to_integer(w) - 1) * 7 + weekday_index(wd) end)

      m = Regex.run(@words_moon_re, s, capture: :all_but_first) ->
        [mo, dm, y] = m
        {mo, dm} = {String.to_integer(mo), String.to_integer(dm)}

        if mo <= 13 and dm <= 28,
          do: words_date(y, fn _ -> (mo - 1) * 28 + dm - 1 end),
          else: {:error, :out_of_range}

      m = Regex.run(@words_leap_re, s, capture: :all_but_first) ->
        [wd, y] = m
        words_date(y, fn _ -> 364 + weekday_index(wd) end)

      true ->
        {:error, :invalid_format}
    end
  end

  @doc "Like `parse_words/1` but raises `ArgumentError`."
  @spec parse_words!(String.t()) :: date
  def parse_words!(s), do: bang(parse_words(s), s)

  defp weekday_index(name), do: Enum.find_index(@weekdays, &(&1 == name))

  defp ordinal_number(digits, suffix) do
    n = String.to_integer(digits)
    if ordinal(n) == digits <> suffix, do: {:ok, n}, else: {:error, :invalid_format}
  end

  defp quarter_words(n, suffix, wd, q, y) do
    with {:ok, n} <- ordinal_number(n, suffix) do
      if n > 13,
        do: {:error, :out_of_range},
        else: words_date(y, fn _ -> q * 91 + (n - 1) * 7 + weekday_index(wd) end)
    end
  end

  # The year rules are the stamp's: no leading zero beyond four digits, no "-0000".
  defp words_date(year, day_fun) do
    digits = String.trim_leading(year, "-")

    cond do
      (byte_size(digits) > 4 and String.starts_with?(digits, "0")) or
          (year != digits and String.to_integer(digits) == 0) ->
        {:error, :invalid_format}

      byte_size(digits) > 9 ->
        {:error, :out_of_range}

      true ->
        y = String.to_integer(year)
        d = day_fun.(y)
        if d < year_length_raw(y), do: {:ok, {y, d}}, else: {:error, :out_of_range}
    end
  end

  # ---------- recurrences ----------

  defguardp is_nth(n, max) when is_integer(n) and n != 0 and n >= -max and n <= max
  defguardp is_iso_weekday(wd) when is_integer(wd) and wd >= 1 and wd <= 7

  @doc """
  The day number of the `n`th given weekday of a quarter: `n` is 1-13, or -1...-13
  counting from the end (the last Friday of a quarter is its 13th); `quarter_number` is
  1-4 and `iso_weekday` is 1 = Monday ... 7 = Sunday. Every quarter is exactly 13 weeks,
  so the answer is the same in every week-year: "every third Monday of the quarter" is
  days 014, 105, 196 and 287. Returns `{:error, :out_of_range}` for any other argument.

      iex> EarthMetricTime.nth_weekday_of_quarter(2026, 4, 11, 4)
      {:ok, 346}
      iex> for q <- 1..4, do: EarthMetricTime.nth_weekday_of_quarter!(2026, q, 3, 1)
      [14, 105, 196, 287]
      iex> EarthMetricTime.nth_weekday_of_quarter(2026, 1, -1, 5)
      {:ok, 88}
  """
  @spec nth_weekday_of_quarter(integer, 1..4, integer, 1..7) :: {:ok, 0..363} | {:error, :out_of_range}
  def nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday)
      when is_week_year(week_year) and quarter_number in 1..4 and is_nth(n, 13) and is_iso_weekday(iso_weekday) do
    week = if n > 0, do: n - 1, else: 13 + n
    {:ok, (quarter_number - 1) * 91 + week * 7 + iso_weekday - 1}
  end

  def nth_weekday_of_quarter(_, _, _, _), do: {:error, :out_of_range}

  @doc "Like `nth_weekday_of_quarter/4` but raises `ArgumentError`."
  @spec nth_weekday_of_quarter!(integer, 1..4, integer, 1..7) :: 0..363
  def nth_weekday_of_quarter!(week_year, quarter_number, n, iso_weekday),
    do:
      bang(
        nth_weekday_of_quarter(week_year, quarter_number, n, iso_weekday),
        {week_year, quarter_number, n, iso_weekday}
      )

  @doc """
  The day number of the `n`th given weekday of a week-year: `n` is 1 to the number of
  weeks (52, or 53 in a long year), or negative counting from the end; `iso_weekday` is
  1 = Monday ... 7 = Sunday. The `n`th Thursday is in ISO week `n`. Returns
  `{:error, :out_of_range}` for any other argument.

      iex> EarthMetricTime.nth_weekday_of_year(2026, 50, 4)
      {:ok, 346}
      iex> {EarthMetricTime.nth_weekday_of_year(2026, 53, 4), EarthMetricTime.nth_weekday_of_year(2025, 53, 4)}
      {{:ok, 367}, {:error, :out_of_range}}
  """
  @spec nth_weekday_of_year(integer, integer, 1..7) :: {:ok, 0..370} | {:error, :out_of_range}
  def nth_weekday_of_year(week_year, n, iso_weekday) when is_week_year(week_year) and is_iso_weekday(iso_weekday) do
    weeks = div(year_length_raw(week_year), 7)

    if is_integer(n) and n != 0 and n >= -weeks and n <= weeks do
      week = if n > 0, do: n - 1, else: weeks + n
      {:ok, week * 7 + iso_weekday - 1}
    else
      {:error, :out_of_range}
    end
  end

  def nth_weekday_of_year(_, _, _), do: {:error, :out_of_range}

  @doc "Like `nth_weekday_of_year/3` but raises `ArgumentError`."
  @spec nth_weekday_of_year!(integer, integer, 1..7) :: 0..370
  def nth_weekday_of_year!(week_year, n, iso_weekday),
    do: bang(nth_weekday_of_year(week_year, n, iso_weekday), {week_year, n, iso_weekday})

  @doc """
  The start (00:00 UTC) of the next `n`th-`iso_weekday`-of-the-quarter strictly after an
  instant, for quarterly recurrences such as "every third Monday of the quarter". `n` and
  `iso_weekday` are as in `nth_weekday_of_quarter/4`. Returns `{:error, :out_of_range}`
  for other arguments or beyond the supported range.

      iex> {:ok, t} = EarthMetricTime.next_quarterly(EarthMetricTime.parse!("2026@346.534"), 3, 1)
      iex> EarthMetricTime.stamp(t, 0)
      "2027@014"
  """
  @spec next_quarterly(t, integer, 1..7) :: {:ok, t} | {:error, :out_of_range}
  def next_quarterly(%__MODULE__{unix_ns: after_ns} = t, n, iso_weekday)
      when is_nth(n, 13) and is_iso_weekday(iso_weekday) do
    y = week_year(t)

    Enum.find_value(for(yy <- [y, y + 1], q <- 1..4, do: {yy, q}), {:error, :out_of_range}, fn {yy, q} ->
      with {:ok, d} <- nth_weekday_of_quarter(yy, q, n, iso_weekday),
           {:ok, next} <- new(yy, d),
           true <- next.unix_ns > after_ns do
        {:ok, next}
      else
        _ -> nil
      end
    end)
  end

  def next_quarterly(%__MODULE__{}, _, _), do: {:error, :out_of_range}

  @doc "Like `next_quarterly/3` but raises `ArgumentError`."
  @spec next_quarterly!(t, integer, 1..7) :: t
  def next_quarterly!(t, n, iso_weekday), do: bang(next_quarterly(t, n, iso_weekday), {t, n, iso_weekday})

  # ---------- arithmetic ----------

  @units %{
    nanosecond: 1,
    microsecond: 1_000,
    millisecond: 1_000_000,
    second: 1_000_000_000,
    microday: 86_400_000,
    centiday: 864_000_000_000,
    deciday: 8_640_000_000_000,
    milliday: 86_400_000_000,
    day: @ns_per_day,
    week: 7 * @ns_per_day
  }

  @doc """
  The instant `amount` units later (earlier if negative). Units: `:nanosecond` (default),
  `:microsecond`, `:millisecond`, `:second`, `:microday`, `:milliday`, `:centiday`, `:deciday`, `:day`, `:week`.
  Raises `ArgumentError` beyond the supported range. There is no year unit: see
  `plus_years/3`.

      iex> EarthMetricTime.parse!("2026@346.534") |> EarthMetricTime.add(250, :milliday) |> EarthMetricTime.stamp(3)
      "2026@346.784"
  """
  @spec add(t, integer, atom) :: t
  def add(%__MODULE__{unix_ns: ns}, amount, unit \\ :nanosecond) when is_integer(amount) and is_map_key(@units, unit),
    do: from_unix_ns!(ns + amount * @units[unit])

  @doc "`a - b` in nanoseconds (negative if `b` is later)."
  @spec diff(t, t) :: integer
  def diff(%__MODULE__{unix_ns: a}, %__MODULE__{unix_ns: b}), do: a - b

  @doc """
  Compares two instants, returning `:lt`, `:eq` or `:gt`, so that
  `Enum.sort(list, EarthMetricTime)` and `Enum.max(list, EarthMetricTime)` work.
  """
  @spec compare(t, t) :: :lt | :eq | :gt
  def compare(%__MODULE__{unix_ns: a}, %__MODULE__{unix_ns: b}) do
    cond do
      a < b -> :lt
      a > b -> :gt
      true -> :eq
    end
  end

  # ---------- formatting (fractions are TRUNCATED, never rounded) ----------

  defp check_precision(precision, min) when is_integer(precision) and precision >= min and precision <= @max_precision,
    do: precision

  defp check_precision(precision, min),
    do:
      raise(ArgumentError, "precision must be an integer from #{min} to #{@max_precision}, got: #{inspect(precision)}")

  defp frac_digits(_ns, 0), do: ""

  defp frac_digits(ns, precision),
    do:
      floor_div(ns * Integer.pow(10, precision), @ns_per_day)
      |> Integer.to_string()
      |> String.pad_leading(precision, "0")

  defp year_text(y), do: if(y < 0, do: "-", else: "") <> String.pad_leading(Integer.to_string(abs(y)), 4, "0")

  defp stamp_with(t, sep, precision, with_year \\ true) do
    check_precision(precision, 0)
    f = fields(t)
    year = if with_year, do: year_text(f.week_year), else: ""
    day = String.pad_leading(Integer.to_string(f.day), 3, "0")
    year <> sep <> day <> if(precision > 0, do: "." <> frac_digits(f.ns_of_day, precision), else: "")
  end

  @doc """
  The canonical stamp, `"2026@346.53412"`. Precision 0 gives the date alone; the maximum
  is 18. With 14 or more digits a stamp carries the instant exactly.

      iex> t = EarthMetricTime.from_unix_ns!(1_796_906_947_968_000_001)
      iex> EarthMetricTime.stamp(t)
      "2026@346.53412"
      iex> EarthMetricTime.parse!(EarthMetricTime.stamp(t, 18)) == t
      true
  """
  @spec stamp(t, 0..18) :: String.t()
  def stamp(t, precision \\ 5), do: stamp_with(t, "@", precision)

  @doc "The whole-day form, `\"2026@346\"`."
  @spec date(t) :: String.t()
  def date(t), do: stamp_with(t, "@", 0)

  @doc "`\"2026emt346.53412\"`: the only fallback where `@` is not allowed."
  @spec restricted(t, 0..18) :: String.t()
  def restricted(t, precision \\ 5), do: stamp_with(t, "emt", precision)

  @doc """
  `"2026%40346.53412"`, for a URL path or query. Never place a stamp directly after `//`:
  `http://2026@046.534/` is user 2026 at host 38.0.2.22.
  """
  @spec url(t, 0..18) :: String.t()
  def url(t, precision \\ 5), do: stamp_with(t, "%40", precision)

  @doc "`\"@346.534\"`: **display only** (the year is implied). Never stored or parsed."
  @spec short(t, 0..18) :: String.t()
  def short(t, precision \\ 3), do: stamp_with(t, "@", precision, false)

  @doc """
  The time alone: `"534emt"` for precision 3, `"534.12emt"` for precision 5.

      iex> EarthMetricTime.time(EarthMetricTime.parse!("2026@346.53412"), 5)
      "534.12emt"
  """
  @spec time(t, 3..18) :: String.t()
  def time(t, precision \\ 3) do
    check_precision(precision, 3)
    <<millidays::binary-size(3), rest::binary>> = frac_digits(ns_of_day(t), precision)
    millidays <> if(rest == "", do: "", else: "." <> rest) <> "emt"
  end

  @doc "`\".534\"`: clock faces only."
  @spec clock(t, 1..18) :: String.t()
  def clock(t, precision \\ 3), do: "." <> frac_digits(ns_of_day(t), check_precision(precision, 1))

  @doc """
  The labelled Modified Julian Date, `"mjd61384.53412"`: a real number truncated toward
  minus infinity.

      iex> EarthMetricTime.mjd(EarthMetricTime.parse!("2026@346.534"), 3)
      "mjd61384.534"
  """
  @spec mjd(t, 0..18) :: String.t()
  def mjd(%__MODULE__{unix_ns: ns}, precision \\ 5) do
    check_precision(precision, 0)
    pow = Integer.pow(10, precision)
    units = floor_div((ns + @mjd_unix_epoch * @ns_per_day) * pow, @ns_per_day)
    mag = abs(units)
    frac = if precision > 0, do: "." <> String.pad_leading(Integer.to_string(rem(mag, pow)), precision, "0"), else: ""
    "mjd" <> if(units < 0, do: "-", else: "") <> Integer.to_string(div(mag, pow)) <> frac
  end

  @ones ~w(zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen
           seventeen eighteen nineteen) |> List.to_tuple()
  @tens {"", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"}

  @doc """
  The spoken English form of a three-digit time (0-999 millidays) or of an instant's time
  of day. The first digit is said as a word, then the last two digits as a number; a
  final `00` is "hundred", `0n` is "oh n", and the suffix is always said.

      iex> Enum.map([534, 500, 505, 41], &EarthMetricTime.spoken/1)
      ["five thirty-four E M T", "five hundred E M T", "five oh five E M T", "zero forty-one E M T"]
  """
  @spec spoken(0..999 | t) :: String.t()
  def spoken(%__MODULE__{} = t), do: spoken(millidays(t))

  def spoken(millidays) when is_integer(millidays) and millidays >= 0 and millidays <= 999 do
    h = div(millidays, 100)
    r = rem(millidays, 100)

    tail =
      cond do
        r == 0 -> "hundred"
        r < 10 -> "oh " <> elem(@ones, r)
        r < 20 -> elem(@ones, r)
        rem(r, 10) == 0 -> elem(@tens, div(r, 10))
        true -> elem(@tens, div(r, 10)) <> "-" <> elem(@ones, rem(r, 10))
      end

    elem(@ones, h) <> " " <> tail <> " E M T"
  end

  def spoken(millidays) when is_integer(millidays),
    do: raise(ArgumentError, "millidays must be from 0 to 999, got: #{millidays}")

  # ---------- parsing (strict) ----------

  @stamp_re ~r/\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z/
  @mjd_re ~r/\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z/
  @time_re ~r/\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z/
  @duration_re ~r/\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|µd)\z/

  # The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if the
  # interval is narrower than a nanosecond and contains none, the floor of its start.
  defp earliest(units, scale) do
    start = units * @ns_per_day
    ceil = -floor_div(-start, scale)
    if ceil * scale < start + @ns_per_day, do: ceil, else: floor_div(start, scale)
  end

  defp frac_to_ns(""), do: 0
  defp frac_to_ns(digits), do: earliest(String.to_integer(digits), Integer.pow(10, byte_size(digits)))

  @doc """
  Parses a stamp (`"2026@346.534"`), a date (`"2026@346"`), the restricted form
  (`"2026emt346.534"`) or a labelled day count (`"mjd61384.534"`, `"MJD 61384.534"`).

  The result is the earliest nanosecond inside the interval the string names (for up to
  11 fraction digits that is exactly the interval's start), so a stamp of 14 or more
  digits parses back to the instant it was made from, and a parsed string formats back
  to itself.

  Parsing is strict: the whole string must match, with no surrounding white space, no
  sign on non-negative years, ASCII digits only, and the day must exist in that
  week-year. The short form, the clock form, a time alone and the URL form (see
  `parse_url/1`) are rejected.

      iex> {:ok, t} = EarthMetricTime.parse("2026@346.534")
      iex> t.unix_ns
      1_796_906_937_600_000_000
      iex> EarthMetricTime.parse("mjd61384.534") == EarthMetricTime.parse("2026emt346.534")
      true
      iex> EarthMetricTime.parse("2025@364")
      {:error, :out_of_range}
      iex> EarthMetricTime.parse("@346.534")
      {:error, :invalid_format}
  """
  @spec parse(String.t()) :: {:ok, t} | {:error, :invalid_format | :out_of_range}
  def parse(s) when is_binary(s) do
    cond do
      m = Regex.run(@stamp_re, s) -> parse_stamp(m)
      m = Regex.run(@mjd_re, s) -> parse_mjd(m)
      true -> {:error, :invalid_format}
    end
  end

  defp parse_stamp([_, sign, year, _sep, day | frac]) do
    cond do
      (byte_size(year) > 4 and String.starts_with?(year, "0")) or (sign == "-" and String.to_integer(year) == 0) ->
        {:error, :invalid_format}

      byte_size(year) > 9 ->
        {:error, :out_of_range}

      true ->
        y = String.to_integer(year)
        new(if(sign == "-", do: -y, else: y), String.to_integer(day), frac_to_ns(List.first(frac, "")))
    end
  end

  defp parse_mjd([_, sign, whole | frac]) do
    frac = List.first(frac, "")
    units = String.to_integer(whole <> frac)

    cond do
      byte_size(whole) > 1 and String.starts_with?(whole, "0") ->
        {:error, :invalid_format}

      sign == "-" and units == 0 ->
        {:error, :invalid_format}

      byte_size(whole) > 15 ->
        {:error, :out_of_range}

      true ->
        units = if sign == "-", do: -units, else: units
        from_unix_ns(earliest(units, Integer.pow(10, byte_size(frac))) - @mjd_unix_epoch * @ns_per_day)
    end
  end

  @doc "Like `parse/1` but raises `ArgumentError`."
  @spec parse!(String.t()) :: t
  def parse!(s), do: bang(parse(s), s)

  @doc "`parse/1` that also accepts the URL spelling `\"2026%40346.534\"`."
  @spec parse_url(String.t()) :: {:ok, t} | {:error, :invalid_format | :out_of_range}
  def parse_url(s) when is_binary(s), do: parse(String.replace(s, "%40", "@", global: false))

  @doc """
  Parses a time alone (`"534emt"`, `"534.12emt"`, or the prose form `"534 EMT"`) into
  nanoseconds since the start of the day. A time alone is not an instant.

      iex> EarthMetricTime.parse_time("534emt")
      {:ok, 46_137_600_000_000}
      iex> EarthMetricTime.parse_time("534")
      {:error, :invalid_format}
  """
  @spec parse_time(String.t()) :: {:ok, non_neg_integer} | {:error, :invalid_format}
  def parse_time(s) when is_binary(s) do
    case Regex.run(@time_re, s) do
      [_, millidays | rest] -> {:ok, frac_to_ns(millidays <> List.first(rest, ""))}
      nil -> {:error, :invalid_format}
    end
  end

  @doc """
  Whether `s` is a valid stamp or date in the `@` form.

  A stamp has the shape of an e-mail address and of `user@host`, and e-mail validators
  accept it. Check this first wherever text is classified as an address, a host or a
  mention, and never auto-link a stamp (SPEC section 4).

      iex> {EarthMetricTime.stamp?("2026@046.534"), EarthMetricTime.stamp?("2026@example.com")}
      {true, false}
  """
  @spec stamp?(term) :: boolean
  def stamp?(s) when is_binary(s), do: String.contains?(s, "@") and match?({:ok, _}, parse(s))
  def stamp?(_), do: false

  # ---------- units of duration (SPEC section 3b) ----------

  @doc "The spec version these functions implement and the shared vectors test: `\"1.0-draft7\"`."
  @spec spec_version() :: String.t()
  def spec_version, do: "1.0-draft7"

  @doc "One day (`d`) in nanoseconds: 86 400 000 000 000 (24 h). The same as `ns_per_day/0`."
  @spec day_ns() :: pos_integer
  def day_ns, do: @ns_per_day

  @doc "One deciday (`dd`, everyday name \"deci\") in nanoseconds: 8 640 000 000 000 (2 h 24 min)."
  @spec deciday_ns() :: pos_integer
  def deciday_ns, do: div(@ns_per_day, 10)

  @doc "One centiday (`cd`, everyday name \"centi\") in nanoseconds: 864 000 000 000 (14 min 24 s)."
  @spec centiday_ns() :: pos_integer
  def centiday_ns, do: div(@ns_per_day, 100)

  @doc "One milliday (`md`, everyday name \"milli\") in nanoseconds: 86 400 000 000 (86.4 s)."
  @spec milliday_ns() :: pos_integer
  def milliday_ns, do: div(@ns_per_day, 1000)

  @doc "One microday (`ud` or `µd`, everyday name \"micro\") in nanoseconds: 86 400 000 (0.0864 s)."
  @spec microday_ns() :: pos_integer
  def microday_ns, do: div(@ns_per_day, 1_000_000)

  @doc """
  The five units of duration, largest first, as `{name, symbol, nanoseconds}`.

      iex> EarthMetricTime.units()
      [{:day, :d, 86_400_000_000_000}, {:deciday, :dd, 8_640_000_000_000}, {:centiday, :cd, 864_000_000_000},
       {:milliday, :md, 86_400_000_000}, {:microday, :ud, 86_400_000}]
  """
  @spec units() :: [{atom, atom, pos_integer}]
  def units do
    [
      {:day, :d, day_ns()},
      {:deciday, :dd, deciday_ns()},
      {:centiday, :cd, centiday_ns()},
      {:milliday, :md, milliday_ns()},
      {:microday, :ud, microday_ns()}
    ]
  end

  # ---------- durations ----------

  @duration_units %{d: 1, dd: 10, cd: 100, md: 1_000, ud: 1_000_000}
  @duration_scale %{"d" => 1, "dd" => 10, "cd" => 100, "md" => 1_000, "ud" => 1_000_000, "µd" => 1_000_000}

  @doc """
  Writes a number of nanoseconds as decimal days (`:d`, the default), decidays (`:dd`),
  centidays (`:cd`), millidays (`:md`) or microdays (`:ud`), truncated toward zero.

      iex> ninety_minutes = 5_400_000_000_000
      iex> {EarthMetricTime.format_duration(ninety_minutes, :d, 4), EarthMetricTime.format_duration(ninety_minutes, :md, 1)}
      {"0.0625d", "62.5md"}
      iex> EarthMetricTime.format_duration(30 * 60 * 1_000_000_000, :cd, 0)
      "2cd"
  """
  @spec format_duration(integer, :d | :dd | :cd | :md | :ud, 0..18) :: String.t()
  def format_duration(ns, unit \\ :d, precision \\ 3) when is_integer(ns) and is_map_key(@duration_units, unit) do
    check_precision(precision, 0)
    pow = Integer.pow(10, precision)
    units = div(abs(ns) * @duration_units[unit] * pow, @ns_per_day)
    frac = if precision > 0, do: "." <> String.pad_leading(Integer.to_string(rem(units, pow)), precision, "0"), else: ""
    if(ns < 0 and units != 0, do: "-", else: "") <> Integer.to_string(div(units, pow)) <> frac <> Atom.to_string(unit)
  end

  @doc """
  Parses a duration written in decimal days (`"0.0625d"`), decidays (`"1dd"`), centidays
  (`"2cd"`), millidays (`"62.5md"`) or microdays (`"10ud"`, also `"10µd"`) into signed
  nanoseconds. The magnitude is the
  smallest one inside the interval the digits name (else truncated toward zero), so a
  formatted duration parses back to a value that formats identically, and 14 fraction
  digits of a day carry a nanosecond duration exactly.
  Strict: an optional `-`, digits with no leading zeros beyond a single `0`, an optional
  `.` with 1 to 18 digits, then the unit; no white space.

      iex> EarthMetricTime.parse_duration("62.5md")
      {:ok, 5_400_000_000_000}
      iex> EarthMetricTime.parse_duration("1 d")
      {:error, :invalid_format}
  """
  @spec parse_duration(String.t()) :: {:ok, integer} | {:error, :invalid_format}
  def parse_duration(s) when is_binary(s) do
    case Regex.run(@duration_re, s) do
      [_, sign, whole, frac, unit] ->
        if byte_size(whole) > 1 and String.starts_with?(whole, "0") do
          {:error, :invalid_format}
        else
          scale = Map.fetch!(@duration_scale, unit)
          # the same rule as for instants, applied to the magnitude
          ns = earliest(String.to_integer(whole <> frac), scale * Integer.pow(10, byte_size(frac)))
          {:ok, if(sign == "-", do: -ns, else: ns)}
        end

      nil ->
        {:error, :invalid_format}
    end
  end

  # ---------- durations in words (SPEC section 3b) ----------

  @dw_formal %{
    d: {"day", "days"},
    dd: {"deciday", "decidays"},
    cd: {"centiday", "centidays"},
    md: {"milliday", "millidays"},
    ud: {"microday", "microdays"}
  }
  @dw_short %{
    d: {"day", "days"},
    dd: {"deci", "deci"},
    cd: {"centi", "centi"},
    md: {"milli", "milli"},
    ud: {"micro", "micro"}
  }
  # word => {symbol, :one | :many | :any}
  @dw_words (for {sym, {one, many}} <- Map.to_list(@dw_formal) ++ Map.to_list(@dw_short), reduce: %{} do
               acc ->
                 if one == many,
                   do: Map.put(acc, one, {sym, :any}),
                   else: acc |> Map.put(one, {sym, :one}) |> Map.put(many, {sym, :many})
             end)
  @dw_re ~r/\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z/

  @doc """
  A duration in words: the number exactly as `format_duration/3` writes it (truncated
  toward zero), a space, and the unit's name.

  Options:

    * `unit:` `:auto` (the default: the largest unit of which the duration holds at least
      one whole, `:d`, `:dd`, `:cd`, `:md`, else `:ud`) or one of those symbols;
    * `style:` `:short` (the default, the everyday names: day/days, and deci, centi,
      milli, micro with no plural) or `:formal` (day, deciday, centiday, milliday,
      microday, with plurals);
    * `precision:` decimals, 0 (the default) to 18.

  The singular is used only when the written number is exactly `1` or `-1`.

      iex> thirty_minutes = 1_800_000_000_000
      iex> EarthMetricTime.duration_words(thirty_minutes)
      "2 centi"
      iex> EarthMetricTime.duration_words(thirty_minutes, style: :formal)
      "2 centidays"
      iex> EarthMetricTime.duration_words(3 * 3_600_000_000_000, style: :formal)
      "1 deciday"
      iex> EarthMetricTime.duration_words(43_200_000_000_000, unit: :d, precision: 1)
      "0.5 days"
  """
  @spec duration_words(integer, keyword) :: String.t()
  def duration_words(ns, opts \\ []) when is_integer(ns) do
    opts = Keyword.validate!(opts, unit: :auto, style: :short, precision: 0)
    unit = if opts[:unit] == :auto, do: auto_unit(ns), else: opts[:unit]

    names =
      case opts[:style] do
        :short -> @dw_short
        :formal -> @dw_formal
        other -> raise ArgumentError, "style must be :short or :formal, got: #{inspect(other)}"
      end

    unless is_map_key(@duration_units, unit),
      do: raise(ArgumentError, "unit must be :auto, :d, :dd, :cd, :md or :ud, got: #{inspect(unit)}")

    text = format_duration(ns, unit, opts[:precision])
    num = binary_part(text, 0, byte_size(text) - byte_size(Atom.to_string(unit)))
    {one, many} = names[unit]
    num <> " " <> if(String.trim_leading(num, "-") == "1", do: one, else: many)
  end

  defp auto_unit(ns), do: Enum.find_value(units(), :ud, fn {_, sym, size} -> if abs(ns) >= size, do: sym end)

  @doc """
  Strictly reads a duration in words, in either style, into signed nanoseconds, with the
  same earliest-value rule as `parse_duration/1`. Spacing and lower case must be exact; a
  singular name needs the number `1` or `-1` and a plural name must not have it.

      iex> EarthMetricTime.parse_duration_words("2 centi")
      {:ok, 1_728_000_000_000}
      iex> EarthMetricTime.parse_duration_words("1 deciday")
      {:ok, 8_640_000_000_000}
      iex> EarthMetricTime.parse_duration_words("1 days")
      {:error, :invalid_format}
  """
  @spec parse_duration_words(String.t()) :: {:ok, integer} | {:error, :invalid_format}
  def parse_duration_words(s) when is_binary(s) do
    with [_, num, word] <- Regex.run(@dw_re, s),
         {sym, number} <- Map.get(@dw_words, word),
         one? = String.trim_leading(num, "-") == "1",
         true <- number == :any or (number == :one and one?) or (number == :many and not one?) do
      parse_duration(num <> Atom.to_string(sym))
    else
      _ -> {:error, :invalid_format}
    end
  end

  @doc "Like `parse_duration_words/1` but raises `ArgumentError`."
  @spec parse_duration_words!(String.t()) :: integer
  def parse_duration_words!(s), do: bang(parse_duration_words(s), s)
end

defimpl String.Chars, for: EarthMetricTime do
  def to_string(t), do: EarthMetricTime.stamp(t, 5)
end

defimpl Inspect, for: EarthMetricTime do
  # The shortest stamp that parses back to exactly this instant. 14 digits always do
  # (SPEC section 3), so at most 15 candidates are tried.
  def inspect(t, _opts) do
    stamp =
      Enum.find_value(0..14, fn p ->
        s = EarthMetricTime.stamp(t, p)
        if EarthMetricTime.parse!(s) == t, do: s
      end)

    "~E[" <> stamp <> "]"
  end
end

if Code.ensure_loaded?(JSON.Encoder) do
  defimpl JSON.Encoder, for: EarthMetricTime do
    # The 18-digit stamp carries the instant exactly; EarthMetricTime.parse/1 restores it.
    def encode(t, encoder), do: encoder.(EarthMetricTime.stamp(t, 18), encoder)
  end
end

if Code.ensure_loaded?(Jason.Encoder) do
  defimpl Jason.Encoder, for: EarthMetricTime do
    # The 18-digit stamp carries the instant exactly; EarthMetricTime.parse/1 restores it.
    def encode(t, opts), do: Jason.Encode.string(EarthMetricTime.stamp(t, 18), opts)
  end
end
