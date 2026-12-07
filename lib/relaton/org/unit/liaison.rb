# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A liaison a unit holds to another unit or to an organization, of the
      # type the body classes it as, over the interval it held.
      class Liaison < Lutaml::Model::Serializable
        attribute :target, UnitRef
        attribute :type, :string
        attribute :valid, Validity
        attribute :source, Source

        xml do
          root "liaison"

          map_element "target", to: :target
          map_element "type", to: :type
          map_element "valid", to: :valid
          map_element "source", to: :source
        end

        key_value do
          map "target", to: :target
          map "type", to: :type
          map "valid", to: :valid
          map "source", to: :source
        end
      end
    end
  end
end
