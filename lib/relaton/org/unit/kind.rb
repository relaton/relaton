# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # What a unit is, in its own body's words and in the shared scheme: the
      # body's scheme, its concept, the shared concept the scheme maps it to,
      # and how long the body's kind of unit stands.
      class Kind < Lutaml::Model::Serializable
        attribute :scheme, :string
        attribute :concept, :string
        attribute :shared, :string
        attribute :duration, :string
        attribute :source, Source

        xml do
          root "kind"

          map_element "scheme", to: :scheme
          map_element "concept", to: :concept
          map_element "shared", to: :shared
          map_element "duration", to: :duration
          map_element "source", to: :source
        end

        key_value do
          map "scheme", to: :scheme
          map "concept", to: :concept
          map "shared", to: :shared
          map "duration", to: :duration
          map "source", to: :source
        end
      end
    end
  end
end
