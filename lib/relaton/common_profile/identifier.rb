# frozen_string_literal: true

module Relaton
  module CommonProfile
    # An identifier a standards body gives an organization in the
    # organizational register of relaton: the scheme the body identifies its
    # units by, the notation the body writes, and whether the identifier is
    # the one the body states the unit by. The identifier is an extension of
    # the profile's Organization that the register states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know the
    # extension ignores it.
    #
    # The notation is kept whole as the body writes it -- "ISO/TC 1" is one
    # notation of the scheme iso-reference, not a number a consumer may
    # decompose.
    class Identifier < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Identifier" }

      # The scheme the body identifies its units by, such as iso-reference
      # or ietf-acronym.
      #
      # @return [String, nil]
      attribute :scheme, :string

      # The notation the body writes the identifier with.
      #
      # @return [String, nil]
      attribute :notation, :string

      # Whether the identifier is the one the body states the unit by, where
      # a body gives a unit several.
      #
      # @return [Boolean, nil]
      attribute :canonical, :boolean

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "scheme", to: :scheme
        map "notation", to: :notation
        map "canonical", to: :canonical
      end
    end
  end
end
