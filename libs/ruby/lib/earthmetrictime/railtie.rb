# frozen_string_literal: true

# Loaded automatically by `require "earthmetrictime"` when Rails is present (as Bundler.require
# does in a Rails app). It registers the :emt_instant attribute type and does nothing else:
# no core extensions, no configuration, no middleware. For Time.current.to_emt and the
# not_emt_stamp validator, require "earthmetrictime/active_support" yourself.

require "rails/railtie"

module EarthMetricTime
  class Railtie < ::Rails::Railtie
    initializer "earthmetrictime.attribute_type" do
      require "earthmetrictime/active_model_type"
    end
  end
end
