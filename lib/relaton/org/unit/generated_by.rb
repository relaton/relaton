# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # How a record was built: the relaton version that wrote it, the parser
      # that read the body, and when the run read it. A hand-built record
      # states none of them, and the record reports that as a finding.
      class GeneratedBy < Lutaml::Model::Serializable
        attribute :relaton, :string
        attribute :parser, :string
        attribute :at, :string, pattern: DATE_PATTERN

        xml do
          root "generated_by"

          map_element "relaton", to: :relaton
          map_element "parser", to: :parser
          map_element "at", to: :at
        end

        key_value do
          map "relaton", to: :relaton
          map "parser", to: :parser
          map "at", to: :at
        end
      end
    end
  end
end
