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

        xml do
          root "name"

          map_attribute "language", to: :language
          map_attribute "script", to: :script
          map_element "text", to: :text
          map_element "valid", to: :valid
        end

        key_value do
          map "language", to: :language
          map "script", to: :script
          map "text", to: :text
          map "valid", to: :valid
        end
      end
    end
  end
end
