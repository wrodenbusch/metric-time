defmodule EarthMetricTime.Sigil do
  @moduledoc """
  The `~E` sigil for Earth Metric Time literals, checked at compile time.

      iex> import EarthMetricTime.Sigil
      iex> ~E[2026@346.534]
      ~E[2026@346.534]
      iex> EarthMetricTime.week_year(~E[mjd61384.534])
      2026

  It is in its own module, to be imported explicitly, because other libraries have used
  `~E` (older Phoenix versions used it for EEx templates).
  """

  @doc "Parses an Earth Metric Time stamp, restricted form or `mjd` day count at compile time."
  defmacro sigil_E({:<<>>, _meta, [string]}, []) when is_binary(string) do
    case EarthMetricTime.parse(string) do
      {:ok, t} -> Macro.escape(t)
      {:error, reason} -> raise ArgumentError, "invalid Earth Metric Time literal ~E[#{string}]: #{reason}"
    end
  end
end
