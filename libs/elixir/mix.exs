defmodule EarthMetricTime.MixProject do
  use Mix.Project

  def project do
    [
      app: :earth_metric_time,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: [
        # Optional integrations: compiled in only when the host application has them.
        {:ecto, "~> 3.11", optional: true},
        {:jason, "~> 1.4", optional: true},
        # For the database integration test only.
        {:ecto_sql, "~> 3.11", only: :test},
        {:postgrex, "~> 0.19", only: :test}
      ],
      escript: [main_module: EarthMetricTime.CLI, name: "emt"],
      description: "Earth Metric Time: one decimal clock and calendar for the whole Earth (2026@346.534)",
      source_url: "https://earthmetrictime.com",
      # No licence has been chosen by the project owner yet; do not publish to Hex.
      package: [licenses: [], links: %{"Website" => "https://earthmetrictime.com"}]
    ]
  end

  def application, do: [extra_applications: []]
end
