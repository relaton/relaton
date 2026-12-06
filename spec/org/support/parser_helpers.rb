# frozen_string_literal: true

# Helpers shared by the specs of the unit parsers, included in every example
# group of this suite. They are never top-level methods: a top-level `def` in
# a spec file becomes a private method of Object for the whole process, so two
# spec files that define the same name with different signatures collide when
# the suite runs in one process. A helper only one parser's spec needs is
# defined inside that spec's `describe` block.
module Relaton
  module Org
    module ParserSpecHelpers
      def feed(path)
        File.read(path, encoding: "UTF-8")
      end

      def unit_of(units, notation)
        units.find do |unit|
          unit.identifiers.any? { |identifier| identifier.notation == notation }
        end
      end

      def statuses_of(unit)
        unit.status.map(&:status)
      end
    end
  end
end

RSpec.configure do |config|
  config.include Relaton::Org::ParserSpecHelpers
end
