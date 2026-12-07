# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # An event in the life of a unit: what happened, when, who made it, who
      # decided it and on what document, which units it concluded and which it
      # brought about, and whether the body states it or the register infers it.
      class Event < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :date, :string, pattern: DATE_PATTERN
        attribute :actor, Agent
        attribute :decided_by, Agent
        attribute :decision, DocumentRef
        attribute :predecessors, UnitRef, collection: true,
                                          initialize_empty: true
        attribute :successors, UnitRef, collection: true, initialize_empty: true
        attribute :certainty, :string, values: %w[stated inferred]
        # Whether the body states the date of the event, or the register
        # supplies it from the snapshot that first states the change: the
        # state of a change is stated by a feed while its date is not.
        attribute :date_certainty, :string, values: %w[stated inferred]
        attribute :source, Source

        xml do
          root "event"

          map_element "type", to: :type
          map_element "date", to: :date
          map_element "actor", to: :actor
          map_element "decidedBy", to: :decided_by
          map_element "decision", to: :decision
          map_element "predecessor", to: :predecessors
          map_element "successor", to: :successors
          map_element "certainty", to: :certainty
          map_element "dateCertainty", to: :date_certainty
          map_element "source", to: :source
        end

        key_value do
          map "type", to: :type
          map "date", to: :date
          map "actor", to: :actor
          map "decidedBy", to: :decided_by
          map "decision", to: :decision
          map "predecessors", to: :predecessors
          map "successors", to: :successors
          map "certainty", to: :certainty
          map "dateCertainty", to: :date_certainty
          map "source", to: :source
        end
      end
    end
  end
end
