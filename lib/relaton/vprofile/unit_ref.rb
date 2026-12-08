# frozen_string_literal: true

module Relaton
  module VProfile
    # A unit of the organizational register of relaton as another record
    # means it: the identifier the register gives it, the scheme and the
    # notation of the identifier the body gives it where the reference is
    # to the body's own notation, and the date the reference is at where
    # the reference is dated.
    #
    # The class is an extension of the profile that the register states
    # within the members prefixed +relaton:+; a consumer of the profile
    # that does not know the extension ignores it.
    class UnitRef < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "UnitRef" }

      # The identifier of the unit in the register, as an absolute URI.
      #
      # @return [String, nil]
      attribute :ref, :string

      # The scheme the body identifies the unit by.
      #
      # @return [String, nil]
      attribute :scheme, :string

      # The notation the body identifies the unit by.
      #
      # @return [String, nil]
      attribute :notation, :string

      # The date the reference is at, where the reference is dated.
      #
      # @return [String, nil]
      attribute :at, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "ref", to: :ref
        map "scheme", to: :scheme
        map "notation", to: :notation
        map "at", to: :at
      end
    end
  end
end
