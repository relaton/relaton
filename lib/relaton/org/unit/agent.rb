# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # An organization or a person a record names: a member, the holder of a
      # post, the body that decided an event, the standards body the unit is a
      # unit of. Referred to by its own identifier, ROR where one exists.
      class Agent < Lutaml::Model::Serializable
        attribute :ref, :string
        attribute :name, :string
        attribute :abbreviation, :string

        xml do
          root "agent"

          map_attribute "ref", to: :ref
          map_attribute "name", to: :name
          map_attribute "abbreviation", to: :abbreviation
        end

        key_value do
          map "ref", to: :ref
          map "name", to: :name
          map "abbreviation", to: :abbreviation
        end
      end
    end
  end
end
