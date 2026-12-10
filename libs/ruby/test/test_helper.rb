# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "earthmetrictime"

module Vectors
  PATH = File.expand_path("../../../vectors/vectors.json", __dir__)
  DATA = JSON.parse(File.read(PATH, encoding: "UTF-8")).freeze
  EXPECTED_INSTANTS = 6576

  def self.[](key)
    DATA.fetch(key)
  end

  def self.fetch(key)
    DATA.fetch(key)
  end
end
