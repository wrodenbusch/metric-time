defmodule EarthMetricTime.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/wrodenbusch/metric-time"

  def project do
    [
      app: :earth_metric_time,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      escript: [main_module: EarthMetricTime.CLI, name: "emt"],
      description: "Earth Metric Time: one decimal clock and calendar for the whole Earth (2026@346.534)",
      source_url: @source_url,
      homepage_url: "https://earthmetrictime.com",
      package: package(),
      docs: docs()
    ]
  end

  def application, do: [extra_applications: []]

  defp deps do
    [
      # Optional integrations: compiled in only when the host application has them.
      {:ecto, "~> 3.11", optional: true},
      {:jason, "~> 1.4", optional: true},
      # Documentation (mix docs, and the docs step of mix hex.publish).
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      # For the database integration test only.
      {:ecto_sql, "~> 3.11", only: :test},
      {:postgrex, "~> 0.19", only: :test}
    ]
  end

  defp package do
    [
      licenses: ["MIT", "Apache-2.0"],
      links: %{
        "Website" => "https://earthmetrictime.com",
        "GitHub" => @source_url,
        "Specification" => "#{@source_url}/blob/main/SPEC.md",
        "Issues" => "#{@source_url}/issues"
      },
      files: ~w(lib .formatter.exs mix.exs README.md STATUS.md CHANGELOG.md LICENSE-MIT LICENSE-APACHE)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "CHANGELOG.md", "STATUS.md", "LICENSE-MIT", "LICENSE-APACHE"],
      source_ref: "v#{@version}",
      # The package lives in a subdirectory of the repository, so the default pattern is wrong.
      # TODO(owner): the tag name assumes the release is tagged v0.1.0 in the main repository.
      source_url_pattern: "#{@source_url}/blob/v#{@version}/libs/elixir/%{path}#L%{line}"
    ]
  end
end
