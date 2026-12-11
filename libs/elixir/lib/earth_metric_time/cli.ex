defmodule EarthMetricTime.CLI do
  @moduledoc """
  The `emt` command-line tool (`mix escript.build`).

      emt now|format|parse|time|batch [-p N] [-form F] [ARG]

  Forms: stamp, date, restricted, url, short, time, clock, mjd. `batch` answers the
  tab-separated protocol shared by every language's tool, one request per line.

  This module exists for the escript only: `main/1` ends the virtual machine with
  `System.halt/1` on errors, so an application should never call it.
  """
  alias EarthMetricTime, as: E

  @doc false
  def main(args) do
    try do
      {opts, rest} = options(args, %{p: nil, form: "stamp"}, [])
      p = opts.p || if opts.form in ["time", "clock", "short"], do: 3, else: 5

      case rest do
        ["now"] -> IO.puts(format(E.now(), opts.form, p))
        ["format", ns] -> IO.puts(format(E.from_unix_ns!(integer(ns)), opts.form, p))
        ["parse", s] -> IO.puts(E.parse!(s).unix_ns)
        ["time", s] -> IO.puts(ok!(E.parse_time(s)))
        ["batch"] -> batch()
        _ -> IO.puts(:stderr, "usage: emt now|format|parse|time|batch [-p N] [-form F] [ARG]") && System.halt(2)
      end
    rescue
      e in ArgumentError -> IO.puts(:stderr, "emt: " <> Exception.message(e)) && System.halt(1)
    end
  end

  defp options([flag, value | rest], opts, acc) when flag in ["-p", "--p"],
    do: options(rest, %{opts | p: integer(value)}, acc)

  defp options([flag, value | rest], opts, acc) when flag in ["-form", "--form"],
    do: options(rest, %{opts | form: value}, acc)

  defp options([arg | rest], opts, acc), do: options(rest, opts, [arg | acc])
  defp options([], opts, acc), do: {opts, Enum.reverse(acc)}

  defp integer(s) do
    if s =~ ~r/\A-?[0-9]+\z/, do: String.to_integer(s), else: raise(ArgumentError, "not an integer: #{inspect(s)}")
  end

  defp ok!({:ok, value}), do: value
  defp ok!({:error, reason}), do: raise(ArgumentError, to_string(reason))

  defp format(t, "stamp", p), do: E.stamp(t, p)
  defp format(t, "date", _), do: E.date(t)
  defp format(t, "restricted", p), do: E.restricted(t, p)
  defp format(t, "url", p), do: E.url(t, p)
  defp format(t, "short", p), do: E.short(t, p)
  defp format(t, "time", p), do: E.time(t, p)
  defp format(t, "clock", p), do: E.clock(t, p)
  defp format(t, "mjd", p), do: E.mjd(t, p)
  defp format(_, form, _), do: raise(ArgumentError, "unknown form #{form}")

  defp batch do
    # Raw bytes in and out: in the default unicode mode a character above U+00FF on standard
    # input raises IO.StreamError (:no_translation) and ends the whole batch; that line must
    # answer ERR instead.
    :ok = :io.setopts(:standard_io, encoding: :latin1)

    IO.binstream(:stdio, :line)
    |> Stream.map(fn line ->
      answer =
        try do
          request(String.split(String.trim_trailing(line, "\n"), "\t"))
        rescue
          _ -> "ERR"
        end

      [answer, ?\n]
    end)
    |> Enum.into(IO.binstream(:stdio, :line))
  end

  defp request(["format", form, p, ns]), do: format(E.from_unix_ns!(integer(ns)), form, integer(p))
  defp request(["parse", s]), do: Integer.to_string(ok!(E.parse(s)).unix_ns)
  defp request(["parseurl", s]), do: Integer.to_string(ok!(E.parse_url(s)).unix_ns)
  defp request(["time", s]), do: Integer.to_string(ok!(E.parse_time(s)))

  defp request(["fields", ns]) do
    f = E.fields(E.from_unix_ns!(integer(ns)))
    b = fn x -> if x, do: 1, else: 0 end

    Enum.join(
      [f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, b.(f.leap_week), b.(f.long_year), f.mjd_day],
      " "
    )
  end

  defp request(["duration", unit, p, ns]) when unit in ["d", "dd", "cd", "md", "ud"],
    do: E.format_duration(integer(ns), String.to_existing_atom(unit), integer(p))

  defp request(["parseduration", s]) do
    ns = ok!(E.parse_duration(s))
    # the shared protocol answers in int64 nanoseconds
    if ns < -9_223_372_036_854_775_808 or ns > 9_223_372_036_854_775_807, do: raise(ArgumentError, "beyond int64")
    Integer.to_string(ns)
  end

  defp request(["spoken", n]), do: E.spoken(integer(n))

  defp request(["plusyears", ns, n, mode]) when mode in ["clamp", "error"] do
    Integer.to_string(
      ok!(E.plus_years(E.from_unix_ns!(integer(ns)), integer(n), overflow: String.to_existing_atom(mode))).unix_ns
    )
  end
end
