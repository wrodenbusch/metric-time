# The Ecto integration test needs a real PostgreSQL: set EMT_TEST_DATABASE_URL.
# Without it that one test is excluded, and this says so.
defmodule EarthMetricTime.TestRepo do
  use Ecto.Repo, otp_app: :earth_metric_time, adapter: Ecto.Adapters.Postgres
end

case System.get_env("EMT_TEST_DATABASE_URL") do
  url when is_binary(url) and url != "" ->
    {:ok, _} = Application.ensure_all_started(:postgrex)
    {:ok, _} = Application.ensure_all_started(:ecto_sql)
    {:ok, _} = EarthMetricTime.TestRepo.start_link(url: url, pool_size: 2, log: false)
    ExUnit.start()

  _ ->
    IO.puts("EMT_TEST_DATABASE_URL is not set: the Ecto/PostgreSQL integration test will NOT run")
    ExUnit.start(exclude: [:postgres])
end
