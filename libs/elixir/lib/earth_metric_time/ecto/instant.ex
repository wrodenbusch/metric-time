if Code.ensure_loaded?(Ecto.Type) do
  defmodule EarthMetricTime.Ecto.Instant do
    @moduledoc """
    An `Ecto.Type` that stores an Earth Metric Time instant as a native timestamp
    (`:utc_datetime_usec`, `timestamptz` on PostgreSQL).

        schema "events" do
          field :at, EarthMetricTime.Ecto.Instant
        end

        # migration
        add :at, :utc_datetime_usec

    The column sorts, compares and indexes as a time. Databases keep microseconds, so
    the sub-microsecond part of an instant is dropped (floored) when it is stored.
    Values outside the years Elixir's `DateTime` supports (-9999 to 9999) cannot be
    dumped and make the changeset invalid. Use `EarthMetricTime.Ecto.UnixNanos` for a
    `bigint` column that keeps every nanosecond.

    `cast/1` accepts an `%EarthMetricTime{}`, a `DateTime`, a `NaiveDateTime` (taken as
    UTC) and any string `EarthMetricTime.parse/1` accepts, so form input such as
    `"2026@346.534"` works.
    """
    use Ecto.Type

    @impl true
    def type, do: :utc_datetime_usec

    @impl true
    def cast(%EarthMetricTime{} = t), do: {:ok, t}
    def cast(%DateTime{} = dt), do: {:ok, EarthMetricTime.from_datetime(dt)}
    def cast(%NaiveDateTime{} = ndt), do: {:ok, EarthMetricTime.from_datetime(ndt)}

    def cast(string) when is_binary(string) do
      case EarthMetricTime.parse(string) do
        {:ok, t} -> {:ok, t}
        {:error, reason} -> {:error, message: "is not an Earth Metric Time stamp (#{reason})"}
      end
    end

    def cast(_), do: :error

    @impl true
    def load(%DateTime{} = dt), do: {:ok, EarthMetricTime.from_datetime(dt)}
    def load(%NaiveDateTime{} = ndt), do: {:ok, EarthMetricTime.from_datetime(ndt)}
    def load(_), do: :error

    @impl true
    def dump(%EarthMetricTime{} = t) do
      case EarthMetricTime.to_datetime(t) do
        {:ok, dt} -> {:ok, dt}
        {:error, _} -> :error
      end
    end

    def dump(_), do: :error

    @impl true
    def equal?(%EarthMetricTime{unix_ns: a}, %EarthMetricTime{unix_ns: b}), do: a == b
    def equal?(a, b), do: a == b
  end

  defmodule EarthMetricTime.Ecto.UnixNanos do
    @moduledoc """
    An `Ecto.Type` that stores an Earth Metric Time instant as a `bigint` of nanoseconds
    since the Unix epoch: exact to the nanosecond, for instants from 1677 to 2262.

        field :at_ns, EarthMetricTime.Ecto.UnixNanos     # migration: add :at_ns, :bigint

    An instant outside that range cannot be dumped (it is never saturated).
    """
    use Ecto.Type

    @min -9_223_372_036_854_775_808
    @max 9_223_372_036_854_775_807

    @impl true
    def type, do: :integer

    @impl true
    defdelegate cast(value), to: EarthMetricTime.Ecto.Instant

    @impl true
    def load(ns) when is_integer(ns) do
      case EarthMetricTime.from_unix_ns(ns) do
        {:ok, t} -> {:ok, t}
        {:error, _} -> :error
      end
    end

    def load(_), do: :error

    @impl true
    def dump(%EarthMetricTime{unix_ns: ns}) when ns >= @min and ns <= @max, do: {:ok, ns}
    def dump(_), do: :error

    @impl true
    def equal?(a, b), do: a == b
  end
end
