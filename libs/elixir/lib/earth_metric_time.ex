defmodule EarthMetricTime do
  @moduledoc """
  Earth Metric Time (<https://earthmetrictime.com>): one decimal clock and one calendar
  for the whole Earth.

      2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
      534emt          the time of day alone

      iex> t = EarthMetricTime.parse!("2026@346.534")
      iex> to_string(t)
      "2026@346.53400"
      iex> {EarthMetricTime.stamp(t, 3), EarthMetricTime.time(t)}
      {"2026@346.534", "534emt"}
      iex> {EarthMetricTime.week_year(t), EarthMetricTime.day(t), EarthMetricTime.weekday(t)}
      {2026, 346, 3}
      iex> EarthMetricTime.to_datetime!(t)
      ~U[2026-12-10 12:48:57.600000Z]

  ## `week_year` is not the Gregorian year

  The year of an EMT date is the ISO 8601 week-numbering year: 1 January 2027 is
  `2026@368`. The accessor is therefore `week_year/1` and nothing here is called plain
  `year`. Days, weeks, weekdays and quarters count from 0. Convert to and from other
  calendars through the instant, never by copying the year number.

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

  @doc """
  The number of days in a week-year: 364, or 371 in a long year.

      iex> Enum.map(2025..2027, &EarthMetricTime.year_length/1)
      [364, 371, 364]
  """
  @spec year_length(integer) :: 364 | 371
  def year_length(week_year) when is_week_year(week_year), do: year_length_raw(week_year)

  @doc """
  Whether a week-year (an integer) or the week-year of an instant has a leap week (371
  days). 71 years in every 400 are long.
  """
  @spec long_year?(integer | t) :: boolean
  def long_year?(week_year) when is_week_year(week_year), do: year_length_raw(week_year) == 371
  def long_year?(%__MODULE__{} = t), do: year_length_raw(week_year(t)) == 371

  @doc """
  The same day number `n` week-years on.

  Given a week-year and a day it returns `{:ok, {week_year, day, clamped?}}`; given an
  instant it returns `{:ok, instant}` with the same time of day. A leap-week day
  (364-370) that lands in a short year becomes day 363 with `:clamp` (the default) and
  is `{:error, :no_such_day}` with `:error`.

      iex> EarthMetricTime.plus_years(2026, 370, 1)
      {:ok, {2027, 363, true}}
      iex> EarthMetricTime.plus_years(2026, 370, 1, :error)
      {:error, :no_such_day}
      iex> {:ok, t} = EarthMetricTime.plus_years(EarthMetricTime.parse!("2026@368.5"), 6)
      iex> EarthMetricTime.stamp(t, 1)
      "2032@368.5"
  """
  def plus_years(week_year_or_instant, day_or_years, years_or_overflow \\ :clamp, overflow \\ :clamp)

  def plus_years(%__MODULE__{} = t, n, overflow, _) when is_integer(n) and overflow in [:clamp, :error] do
    f = fields(t)

    with {:ok, {y, d, _}} <- plus_years(f.week_year, f.day, n, overflow) do
      new(y, d, f.ns_of_day)
    end
  end

  def plus_years(week_year, day, n, overflow)
      when is_week_year(week_year) and is_integer(day) and is_integer(n) and overflow in [:clamp, :error] do
    y = week_year + n

    cond do
      day < 0 or day >= year_length_raw(week_year) -> {:error, :out_of_range}
      not is_week_year(y) -> {:error, :out_of_range}
      day < year_length_raw(y) -> {:ok, {y, day, false}}
      overflow == :clamp -> {:ok, {y, 363, true}}
      true -> {:error, :no_such_day}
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

  @doc "The earliest and latest representable instants."
  def min, do: %__MODULE__{unix_ns: min_ns()}
  @doc false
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
  def unix_ns(%__MODULE__{unix_ns: ns}), do: ns
  @doc "The day number counted from 1970-01-01 (negative before it)."
  def unix_day(%__MODULE__{unix_ns: ns}), do: floor_div(ns, @ns_per_day)
  @doc "Nanoseconds since the day began at 00:00 UTC."
  def ns_of_day(%__MODULE__{unix_ns: ns}), do: mod(ns, @ns_per_day)
  @doc "The whole Modified Julian Date."
  def mjd_day(t), do: unix_day(t) + @mjd_unix_epoch
  @doc "Day of the week: 0 = Monday ... 6 = Sunday."
  def weekday(t), do: weekday_of_unix_day(unix_day(t))
  @doc "The ISO 8601 week-numbering year. **Not** the Gregorian year."
  def week_year(t), do: fields(t).week_year
  @doc "Day of the week-year, counting from 0 (0-363, or 0-370 in a long year)."
  def day(t), do: fields(t).day
  @doc "Week of the week-year, counting from 0. The ISO week number is `week + 1`."
  def week(t), do: fields(t).week
  @doc "The 91-day quarter, 0-3; 4 means the leap week, which belongs to no quarter."
  def quarter(t), do: fields(t).quarter
  @doc "Whether the instant falls in the leap week (days 364-370)."
  def leap_week?(t), do: fields(t).leap_week
  @doc "The thousandths of the day elapsed, 0-999, truncated."
  def millidays(t), do: div(ns_of_day(t), div(@ns_per_day, 1000))

  @doc """
  Every field at once, as a map.

      iex> EarthMetricTime.fields(EarthMetricTime.parse!("2026@346.534"))
      %{week_year: 2026, day: 346, ns_of_day: 46_137_600_000_000, weekday: 3, week: 49, quarter: 3,
        leap_week: false, long_year: true, mjd_day: 61_384}
  """
  @spec fields(t) :: map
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

  # ---------- arithmetic ----------

  @units %{
    nanosecond: 1,
    microsecond: 1_000,
    millisecond: 1_000_000,
    second: 1_000_000_000,
    microday: 86_400_000,
    milliday: 86_400_000_000,
    day: @ns_per_day,
    week: 7 * @ns_per_day
  }

  @doc """
  The instant `amount` units later (earlier if negative). Units: `:nanosecond` (default),
  `:microsecond`, `:millisecond`, `:second`, `:microday`, `:milliday`, `:day`, `:week`.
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
  def date(t), do: stamp_with(t, "@", 0)

  @doc "`\"2026emt346.53412\"`: the only fallback where `@` is not allowed."
  def restricted(t, precision \\ 5), do: stamp_with(t, "emt", precision)

  @doc """
  `"2026%40346.53412"`, for a URL path or query. Never place a stamp directly after `//`:
  `http://2026@046.534/` is user 2026 at host 38.0.2.22.
  """
  def url(t, precision \\ 5), do: stamp_with(t, "%40", precision)

  @doc "`\"@346.534\"`: **display only** (the year is implied). Never stored or parsed."
  def short(t, precision \\ 3), do: stamp_with(t, "@", precision, false)

  @doc """
  The time alone: `"534emt"` for precision 3, `"534.12emt"` for precision 5.

      iex> EarthMetricTime.time(EarthMetricTime.parse!("2026@346.53412"), 5)
      "534.12emt"
  """
  def time(t, precision \\ 3) do
    check_precision(precision, 3)
    <<millidays::binary-size(3), rest::binary>> = frac_digits(ns_of_day(t), precision)
    millidays <> if(rest == "", do: "", else: "." <> rest) <> "emt"
  end

  @doc "`\".534\"`: clock faces only."
  def clock(t, precision \\ 3), do: "." <> frac_digits(ns_of_day(t), check_precision(precision, 1))

  @doc """
  The labelled Modified Julian Date, `"mjd61384.53412"`: a real number truncated toward
  minus infinity.

      iex> EarthMetricTime.mjd(EarthMetricTime.parse!("2026@346.534"), 3)
      "mjd61384.534"
  """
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
  @duration_re ~r/\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|µd)\z/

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

  # ---------- durations ----------

  @duration_units %{d: 1, md: 1_000, ud: 1_000_000}

  @doc """
  Writes a number of nanoseconds as decimal days (`:d`), millidays (`:md`) or microdays
  (`:ud`), truncated toward zero.

      iex> ninety_minutes = 5_400_000_000_000
      iex> {EarthMetricTime.format_duration(ninety_minutes, :d, 4), EarthMetricTime.format_duration(ninety_minutes, :md, 1)}
      {"0.0625d", "62.5md"}
  """
  @spec format_duration(integer, :d | :md | :ud, 0..18) :: String.t()
  def format_duration(ns, unit \\ :d, precision \\ 3) when is_integer(ns) and is_map_key(@duration_units, unit) do
    check_precision(precision, 0)
    pow = Integer.pow(10, precision)
    units = div(abs(ns) * @duration_units[unit] * pow, @ns_per_day)
    frac = if precision > 0, do: "." <> String.pad_leading(Integer.to_string(rem(units, pow)), precision, "0"), else: ""
    if(ns < 0 and units != 0, do: "-", else: "") <> Integer.to_string(div(units, pow)) <> frac <> Atom.to_string(unit)
  end

  @doc """
  Parses a duration written in decimal days (`"0.0625d"`), millidays (`"62.5md"`) or
  microdays (`"10ud"`, also `"10µd"`) into signed nanoseconds. The magnitude is the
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
          scale = if unit == "d", do: 1, else: if(unit == "md", do: 1_000, else: 1_000_000)
          # the same rule as for instants, applied to the magnitude
          ns = earliest(String.to_integer(whole <> frac), scale * Integer.pow(10, byte_size(frac)))
          {:ok, if(sign == "-", do: -ns, else: ns)}
        end

      nil ->
        {:error, :invalid_format}
    end
  end
end

defimpl String.Chars, for: EarthMetricTime do
  def to_string(t), do: EarthMetricTime.stamp(t, 5)
end

defimpl Inspect, for: EarthMetricTime do
  # The shortest stamp that parses back to exactly this instant: all 18 digits with the
  # trailing zeros removed (a shorter stamp with the same start names the same nanosecond).
  def inspect(t, _opts) do
    full = EarthMetricTime.stamp(t, 18) |> String.trim_trailing("0") |> String.trim_trailing(".")
    "~E[" <> full <> "]"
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
