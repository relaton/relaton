# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      # The provenance every parser stamps on the records it writes: the
      # version of the record model, and the relaton version, the parser and
      # the run time that produced them (the critique's D8). A hand-built record
      # states none of them and its record reports the gap.
      module Provenance
        module_function

        #
        # Stamps the records a parser wrote with the model version and the
        # provenance of the run
        #
        # @param units [Array<Relaton::Org::Unit>]
        # @param at [String] when the run read the body
        # @param parser [String] the parser that wrote the records
        # @return [Array<Relaton::Org::Unit>]
        def stamp(units, at:, parser:)
          units.each do |unit|
            unit.schema_version = Unit::SCHEMA_VERSION
            unit.generated_by = Unit::GeneratedBy.new(
              relaton: Relaton::VERSION, parser: parser, at: at,
            )
          end
          units
        end
      end
    end
  end
end
