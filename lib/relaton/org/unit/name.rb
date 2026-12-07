# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A name or an abbreviation of a unit, in one language and script, over
      # the interval the body used it.
      class Name < Lutaml::Model::Serializable
        attribute :language, :string
        attribute :script, :string
        attribute :text, :string
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "name"

          map_attribute "language", to: :language
          map_attribute "script", to: :script
          map_element "text", to: :text
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "language", to: :language
          map "script", to: :script
          map "text", to: :text
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
