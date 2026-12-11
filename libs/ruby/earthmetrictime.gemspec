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
  spec.homepage = "https://earthmetrictime.org"
  spec.licenses = ["MIT", "Apache-2.0"]
  spec.required_ruby_version = ">= 2.7"
  spec.metadata = {
    "homepage_uri" => "https://earthmetrictime.org",
    "source_code_uri" => "https://github.com/wrodenbusch/metric-time/tree/main/libs/ruby",
    "bug_tracker_uri" => "https://github.com/wrodenbusch/metric-time/issues",
    "changelog_uri" => "https://github.com/wrodenbusch/metric-time/blob/main/libs/ruby/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }
  # The licence texts must travel with every copy (MIT; Apache-2.0 section 4(a)).
  spec.files = Dir["lib/**/*.rb"] + %w[README.md STATUS.md CHANGELOG.md LICENSE-MIT LICENSE-APACHE]
  spec.require_paths = ["lib"]
end
