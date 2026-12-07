# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A post of a unit: the role the post is, the person or the organization
      # holding it, and the term it is held for.
      class Post < Lutaml::Model::Serializable
        attribute :role, :string
        attribute :holder, Agent
        attribute :term, Validity
        attribute :period, :string
        attribute :source, Source

        xml do
          root "post"

          map_element "role", to: :role
          map_element "holder", to: :holder
          map_element "term", to: :term
          map_element "period", to: :period
          map_element "source", to: :source
        end

        key_value do
          map "role", to: :role
          map "holder", to: :holder
          map "term", to: :term
          map "period", to: :period
          map "source", to: :source
        end
      end
    end
  end
end
