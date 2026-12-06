# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # The secretariat of a unit: the organization that holds it, over the
      # interval it held it. A register answers which units a body is the
      # secretariat of.
      class Secretariat < Lutaml::Model::Serializable
        attribute :organization, Agent
        attribute :valid, Validity

        xml do
          root "secretariat"

          map_element "organization", to: :organization
          map_element "valid", to: :valid
        end

        key_value do
          map "organization", to: :organization
          map "valid", to: :valid
        end
      end
    end
  end
end
