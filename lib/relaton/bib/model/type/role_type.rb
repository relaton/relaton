# frozen_string_literal: true

module Relaton
  module Bib
    class RoleType < Lutaml::Model::Type::String
      # The wire spellings a document may still carry, mapped to the value the
      # vocabulary emits.
      ALIASES = {
        "reazer" => "realizer",
        "reader" => "realizer",
      }.freeze

      def self.cast(value, options = EMPTY_OPTIONS)
        value = ALIASES.fetch(value, value) if value.is_a?(::String)
        super
      end
    end
  end
end
