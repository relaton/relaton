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

        xml do
          root "membership"

          map_element "member", to: :member
          map_element "role", to: :role
          map_element "period", to: :period
          map_element "valid", to: :valid
        end

        key_value do
          map "member", to: :member
          map "role", to: :role
          map "period", to: :period
          map "valid", to: :valid
        end
      end
    end
  end
end
