# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A unit-to-unit fact that is not a liaison: a mirror committee mirrors
      # the international body its record names, and a committee may hold a
      # standardization target. The type is a shared value of the functions
      # scheme, and the target is a unit reference or an organization, never
      # both — the same shape a parentage states.
      class Relation < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :unit, UnitRef
        attribute :organization, Agent
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "relation"

          map_element "type", to: :type
          map_element "unit", to: :unit
          map_element "organization", to: :organization
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "type", to: :type
          map "unit", to: :unit
          map "organization", to: :organization
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
