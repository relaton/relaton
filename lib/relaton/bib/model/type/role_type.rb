# frozen_string_literal: true

module Relaton
  module Bib
    # The type of a contributor role: a vocabulary string that accepts the
    # `reazer` spelling documents carried for years and casts it to `reader`,
    # so every input — XML, JSON, YAML or a constructor — reads the corrected
    # value, and only `reader` is ever serialized.
    class RoleType < Lutaml::Model::Type::String
      # The wire spellings a document may still carry, mapped to the value the
      # vocabulary emits.
      ALIASES = { "reazer" => "reader" }.freeze

      def self.cast(value, options = EMPTY_OPTIONS)
        value = ALIASES.fetch(value, value) if value.is_a?(::String)
        super
      end
    end
  end
end
