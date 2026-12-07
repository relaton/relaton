# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # How a unit is reached, over the interval the way held. The type is free
      # text here: the kinds of contact belong to the Common Profile, not to
      # this record.
      class Contact < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :value, :string
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "contact"

          map_element "type", to: :type
          map_element "value", to: :value
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "type", to: :type
          map "value", to: :value
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
