# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # The interval a fact of the record holds for. A date keeps the precision
      # the body states it at: a year, a year and a month, or a full date.
      class Validity < Lutaml::Model::Serializable
        attribute :from, :string, pattern: DATE_PATTERN
        attribute :to, :string, pattern: DATE_PATTERN

        xml do
          root "valid"

          map_element "from", to: :from
          map_element "to", to: :to
        end

        key_value do
          map "from", to: :from
          map "to", to: :to
        end
      end
    end
  end
end
