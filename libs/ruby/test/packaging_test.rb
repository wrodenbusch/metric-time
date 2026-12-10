# frozen_string_literal: true

require "test_helper"

# What ships inside the built gem. Regression tests for the pre-release review of 2026-12-10:
# the licence texts were missing from the gem, and the shipped STATUS.md said there was no licence.
class PackagingTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def spec
    @spec ||= Dir.chdir(ROOT) { Gem::Specification.load("earthmetrictime.gemspec") }
  end

  def test_licence_texts_ship_in_the_gem
    assert_equal %w[Apache-2.0 MIT], spec.licenses.sort
    %w[LICENSE-MIT LICENSE-APACHE README.md STATUS.md CHANGELOG.md].each do |f|
      assert_includes spec.files, f
      assert File.file?(File.join(ROOT, f)), "#{f} missing on disk"
    end
    assert_includes File.read(File.join(ROOT, "LICENSE-MIT")), "MIT License"
    assert_includes File.read(File.join(ROOT, "LICENSE-APACHE")), "Apache License"
  end

  def test_no_shipped_file_says_there_is_no_licence
    spec.files.each do |f|
      text = File.read(File.join(ROOT, f), encoding: "UTF-8")
      stale = text[/.{0,40}(?:not chosen a licen[cs]e|Nonstandard|no LICENSE file).{0,40}/i]
      assert_nil stale, "#{f} says there is no licence: #{stale.inspect}"
    end
  end

  def test_metadata
    assert_equal "true", spec.metadata["rubygems_mfa_required"]
    %w[homepage_uri source_code_uri bug_tracker_uri changelog_uri].each do |k|
      assert_match %r{\Ahttps://}, spec.metadata[k], k
    end
    assert_equal EarthMetricTime::VERSION, spec.version.to_s
    assert_match(/\A1\.0-draft\d+\z/, EarthMetricTime::SPEC_VERSION)
  end
end
