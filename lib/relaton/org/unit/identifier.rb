# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # An identifier a body gives a unit. The notation is the identifier, kept
      # whole as the body writes it; a path decomposes a positional notation
      # into its parts and never becomes the identity.
      class Identifier < Lutaml::Model::Serializable
        attribute :scheme, :string
        attribute :notation, :string
        attribute :canonical, :boolean
        attribute :path, :string, collection: true, initialize_empty: true
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "identifier"

          map_attribute "scheme", to: :scheme
          map_attribute "canonical", to: :canonical
          map_element "notation", to: :notation
          map_element "path", to: :path
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "scheme", to: :scheme
          map "notation", to: :notation
          map "canonical", to: :canonical
          map "path", to: :path
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
