# frozen_string_literal: true

require_relative "lib/earthmetrictime/version"

Gem::Specification.new do |spec|
  spec.name = "earthmetrictime"
  spec.version = EarthMetricTime::VERSION
  spec.authors = ["Earth Metric Time contributors"]
  spec.summary = "Earth Metric Time: one decimal clock and calendar for the whole Earth (2026@346.534)."
  spec.description = "Converts between Ruby's Time, Date and DateTime and Earth Metric Time, an exact " \
                     "decimal rewriting of UTC: a week-year, a day number and the fraction of the day elapsed. " \
                     "Pure integer arithmetic, no dependencies, no monkey-patching by default."
  spec.homepage = "https://earthmetrictime.com"
  # The project owner has not chosen a licence yet. "Nonstandard" is RubyGems' value for
  # "not an SPDX licence"; see STATUS.md.
  spec.license = "Nonstandard"
  spec.required_ruby_version = ">= 2.7"
  spec.metadata = { "homepage_uri" => "https://earthmetrictime.com" }
  spec.files = Dir["lib/**/*.rb"] + %w[README.md STATUS.md]
  spec.require_paths = ["lib"]
end
