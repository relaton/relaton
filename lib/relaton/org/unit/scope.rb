# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # The scope of a unit in one language: what the body constitutes it to
      # do, over the term the scope was given for.
      class Scope < Lutaml::Model::Serializable
        attribute :language, :string
        attribute :text, :string
        attribute :period, :string
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "scope"

          map_attribute "language", to: :language
          map_element "text", to: :text
          map_element "period", to: :period
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "language", to: :language
          map "text", to: :text
          map "period", to: :period
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
