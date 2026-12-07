# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # The charter a unit works under, over the interval it applied.
      class Charter < Lutaml::Model::Serializable
        attribute :document, DocumentRef
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "charter"

          map_element "document", to: :document
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "document", to: :document
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
