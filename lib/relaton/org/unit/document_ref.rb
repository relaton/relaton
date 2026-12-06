# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A document a record cites without holding it: the decision an event
      # names, the charter a unit works under. Resolved to a bibliographic item
      # by the caller that holds the register.
      class DocumentRef < Lutaml::Model::Serializable
        attribute :ref, :string
        attribute :identifier, :string

        xml do
          root "document"

          map_attribute "ref", to: :ref
          map_attribute "identifier", to: :identifier
        end

        key_value do
          map "ref", to: :ref
          map "identifier", to: :identifier
        end
      end
    end
  end
end
