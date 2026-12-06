# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # A unit as another record means it: the identifier a body gives it, the
      # register URI where it has one, and the date the reference is at where
      # the reference is dated.
      class UnitRef < Lutaml::Model::Serializable
        attribute :ref, :string
        attribute :scheme, :string
        attribute :notation, :string
        attribute :at, :string, pattern: DATE_PATTERN

        xml do
          root "unitRef"

          map_attribute "ref", to: :ref
          map_attribute "scheme", to: :scheme
          map_attribute "notation", to: :notation
          map_attribute "at", to: :at
        end

        key_value do
          map "ref", to: :ref
          map "scheme", to: :scheme
          map "notation", to: :notation
          map "at", to: :at
        end
      end
    end
  end
end
