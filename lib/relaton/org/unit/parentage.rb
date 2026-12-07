# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A parent of a unit, over the interval the parentage held: the unit a
      # subcommittee is under, or the organization a joint committee is a
      # committee of, and never both. A unit has one record however many parents
      # it has; its paths are computed from the set.
      class Parentage < Lutaml::Model::Serializable
        attribute :unit, UnitRef
        attribute :organization, Agent
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "parent"

          map_element "unit", to: :unit
          map_element "organization", to: :organization
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "unit", to: :unit
          map "organization", to: :organization
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
