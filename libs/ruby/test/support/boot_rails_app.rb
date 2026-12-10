# frozen_string_literal: true

# Run in a child process by railtie_test.rb: boots a minimal Rails application the way a real
# one loads gems (rails first, then this gem) and prints what the Railtie did.
ENV["DATABASE_URL"] = "sqlite3::memory:" # no config/database.yml in this throwaway app
require "tmpdir"
require "logger"
require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "earthmetrictime"

class EmtBootApp < Rails::Application
  config.load_defaults Rails::VERSION::STRING.to_f
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "test"
  config.root = Dir.mktmpdir("emt-rails-boot")
end

before = defined?(EarthMetricTime::InstantType) ? "loaded-before-boot" : "not-loaded-before-boot"
Rails.application.initialize!

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:events) { |t| t.datetime :at, precision: 6 } }
class Event < ActiveRecord::Base
  attribute :at, :emt_instant
end
e = Event.create!(at: "2026@346.534")

puts [
  "railtie=#{EarthMetricTime::Railtie.instance.class.name}",
  before,
  "active_model=#{ActiveModel::Type.lookup(:emt_instant).class.name}",
  "active_record=#{ActiveRecord::Type.lookup(:emt_instant).class.name}",
  "roundtrip=#{Event.find(e.id).at.stamp(3)}",
  "time_patched=#{Time.now.respond_to?(:to_emt)}",
  "twz_patched=#{Time.zone.now.respond_to?(:to_emt)}",
  "rails=#{Rails::VERSION::STRING}"
].join("\n")
