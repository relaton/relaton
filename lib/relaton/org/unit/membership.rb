# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A member of a unit with the role the member holds, over the term the
      # membership runs for.
      class Membership < Lutaml::Model::Serializable
        attribute :member, Agent
        attribute :role, :string
        attribute :period, :string
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "membership"

          map_element "member", to: :member
          map_element "role", to: :role
          map_element "period", to: :period
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "member", to: :member
          map "role", to: :role
          map "period", to: :period
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
