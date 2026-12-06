# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A parent of a unit, over the interval the parentage held. A unit has one
      # record however many parents it has; its paths are computed from the set.
      class Parentage < Lutaml::Model::Serializable
        attribute :unit, UnitRef
        attribute :valid, Validity

        xml do
          root "parent"

          map_element "unit", to: :unit
          map_element "valid", to: :valid
        end

        key_value do
          map "unit", to: :unit
          map "valid", to: :valid
        end
      end
    end
  end
end
