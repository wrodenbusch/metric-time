defmodule EarthMetricTime.EctoTest do
  # Runs against a real PostgreSQL when EMT_TEST_DATABASE_URL is set (see test_helper.exs);
  # the type-level tests below it always run.
  use ExUnit.Case, async: false
  alias EarthMetricTime, as: E
  alias EarthMetricTime.Ecto.{Instant, UnixNanos}
  import Ecto.Query

  defmodule Event do
    use Ecto.Schema

    @primary_key {:n, :integer, autogenerate: false}
    schema "emt_events" do
      field(:at, EarthMetricTime.Ecto.Instant)
      field(:at_ns, EarthMetricTime.Ecto.UnixNanos)
      field(:stamp, :string)
    end
  end

  @vectors Path.expand("../../../vectors/vectors.json", __DIR__) |> File.read!() |> JSON.decode!()
  @t E.parse!("2026@346.534")

  test "cast, dump and load without a database" do
    assert Instant.type() == :utc_datetime_usec and UnixNanos.type() == :integer
    assert Instant.cast("2026@346.534") == {:ok, @t}
    assert Instant.cast("mjd61384.534") == {:ok, @t}
    assert Instant.cast(~U[2026-12-10 12:48:57.600000Z]) == {:ok, @t}
    assert Instant.cast(~N[2026-12-10 12:48:57.600000]) == {:ok, @t}
    assert Instant.cast(@t) == {:ok, @t}
    assert {:error, [message: message]} = Instant.cast("2025@364")
    assert message =~ "out_of_range"
    assert Instant.cast(42) == :error
    assert Instant.dump(@t) == {:ok, ~U[2026-12-10 12:48:57.600000Z]}
    # Sub-microsecond digits are floored, also before 1970.
    assert Instant.dump(E.add(@t, 999)) == {:ok, ~U[2026-12-10 12:48:57.600000Z]}
    assert Instant.dump(E.from_unix_ns!(-1)) == {:ok, ~U[1969-12-31 23:59:59.999999Z]}
    assert Instant.dump(E.max()) == :error
    assert Instant.load(~U[2026-12-10 12:48:57.600000Z]) == {:ok, @t}
    assert Instant.load("2026@346.534") == :error
    assert UnixNanos.dump(@t) == {:ok, 1_796_906_937_600_000_000}
    assert UnixNanos.load(1_796_906_937_600_000_000) == {:ok, @t}
    assert UnixNanos.dump(E.parse!("3000@000")) == :error
    assert UnixNanos.cast("2026emt346.534") == {:ok, @t}

    # In a changeset, with a stamp typed into a form.
    changeset =
      Ecto.Changeset.cast(%Event{}, %{"n" => 1, "at" => "2026@346.534", "at_ns" => "2026@346.534"}, [:n, :at, :at_ns])

    assert changeset.valid? and changeset.changes.at == @t
    refute Ecto.Changeset.cast(%Event{}, %{"at" => "@346.534"}, [:at]).valid?
  end

  test "Jason encodes the 18-digit stamp" do
    assert Jason.encode!(%{at: @t}) == ~s({"at":"2026@346.534000000000000000"})
    assert @t |> Jason.encode!() |> Jason.decode!() |> E.parse!() == @t
  end

  @tag :postgres
  test "vectors through PostgreSQL" do
    repo = EarthMetricTime.TestRepo
    repo.query!("drop table if exists emt_events")
    repo.query!("create table emt_events (n integer primary key, at timestamptz not null, at_ns bigint, stamp text)")
    on_exit(fn -> repo.query!("drop table if exists emt_events") end)

    all = @vectors["instants"] |> Enum.map(&E.from_unix_ns!(String.to_integer(&1["unix_ns"]))) |> Enum.with_index()
    assert length(all) == 6576

    # Elixir's DateTime covers years -9999 to 9999; PostgreSQL itself starts in 4713 BC.
    pg_min = E.parse!("mjd-2400000.5")

    {storable, beyond} =
      Enum.split_with(all, fn {t, _} -> match?({:ok, _}, Instant.dump(t)) and E.compare(t, pg_min) != :lt end)

    for {t, _} <- beyond do
      assert abs(E.week_year(t)) >= 9999 or E.compare(t, pg_min) == :lt

      if match?({:ok, _}, Instant.dump(t)) do
        assert_raise Postgrex.Error, fn -> repo.insert_all(Event, [%{n: -1, at: t}]) end
      end
    end

    floor_micros = fn t -> E.from_unix_ns!(t.unix_ns - Integer.mod(t.unix_ns, 1000)) end

    rows =
      for {t, n} <- storable do
        exact = if match?({:ok, _}, UnixNanos.dump(t)), do: t
        %{n: n, at: t, at_ns: exact, stamp: E.stamp(t, 18)}
      end

    inserted = rows |> Enum.chunk_every(1000) |> Enum.map(&elem(repo.insert_all(Event, &1), 0)) |> Enum.sum()
    assert inserted == length(storable)

    read = repo.all(from(e in Event, order_by: [e.at, e.n]))
    by_n = Map.new(storable, fn {t, n} -> {n, t} end)

    for e <- read do
      want = by_n[e.n]
      assert e.at == floor_micros.(want), "row #{e.n}"
      assert e.at_ns == if(match?({:ok, _}, UnixNanos.dump(want)), do: want), "row #{e.n}"
      assert E.parse!(e.stamp) == want
    end

    assert Enum.sort_by(read, & &1.at.unix_ns) |> Enum.map(& &1.at) == Enum.map(read, & &1.at),
           "ORDER BY agrees with instant ordering"

    exact = Enum.count(read, & &1.at_ns)

    # PostgreSQL's own ISO week calendar, for rows with week-year >= 1.
    iso = repo.query!("select n, to_char(at at time zone 'UTC', 'IYYY IW ID') from emt_events").rows

    checked =
      for [n, text] <- iso, f = E.fields(by_n[n]), f.week_year >= 1 do
        pad = fn v, w -> String.pad_leading(Integer.to_string(v), w, "0") end
        assert text == "#{pad.(f.week_year, 4)} #{pad.(f.week + 1, 2)} #{f.weekday + 1}", "row #{n}"
      end

    # Queries with an instant as a parameter, typed by the schema.
    later = repo.aggregate(from(e in Event, where: e.at > ^@t), :count)
    assert later == Enum.count(storable, fn {t, _} -> floor_micros.(t).unix_ns > @t.unix_ns end)

    assert repo.one(from(e in Event, where: e.at_ns == ^@t, select: count())) ==
             Enum.count(storable, fn {t, _} -> t == @t end)

    assert_raise Ecto.Query.CastError, fn -> repo.all(from(e in Event, where: e.at == ^"nonsense")) end

    IO.puts(
      "\nEcto/PostgreSQL: #{length(read)} of 6576 vector instants stored and read back; #{length(beyond)} outside " <>
        "DateTime's years or before PostgreSQL's range; #{exact} exact through bigint; #{length(checked)} agree with PostgreSQL's ISO week"
    )

    assert length(read) + length(beyond) == 6576 and length(read) > 6000
  end
end
