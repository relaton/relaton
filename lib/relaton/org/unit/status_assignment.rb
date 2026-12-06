# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # One assignment of a status to a unit. A unit has zero or more, each over
      # its own interval, so the register answers the status of a unit at a date
      # and keeps the transitions a body dates.
      class StatusAssignment < Lutaml::Model::Serializable
        attribute :status, :string
        attribute :period, :string
        attribute :valid, Validity
        attribute :source, Source
        attribute :certainty, :string, values: %w[stated inferred]

        xml do
          root "status"

          map_attribute "status", to: :status
          map_element "period", to: :period
          map_element "valid", to: :valid
          map_element "source", to: :source
          map_element "certainty", to: :certainty
        end

        key_value do
          map "status", to: :status
          map "period", to: :period
          map "valid", to: :valid
          map "source", to: :source
          map "certainty", to: :certainty
        end
      end
    end
  end
end
