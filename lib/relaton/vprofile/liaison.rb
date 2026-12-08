# frozen_string_literal: true

module Relaton
  module VProfile
    # A liaison a unit of the organizational register of relaton holds to
    # another unit or to an organization, of the type the body classes it
    # as. The liaison is an association of organizations, which the
    # profile states no class for: the entry is an extension of the
    # profile's Organization that the register states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know
    # the extension ignores it.
    class Liaison < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Liaison" }

      # The unit or the organization the liaison is held to. A target is
      # present in every liaison.
      #
      # @return [UnitRef, nil]
      attribute :target, UnitRef, required: true

      # The type the body classes the liaison as.
      #
      # @return [String, nil]
      attribute :type, :string

      # The period the liaison is held for. Where the validity is absent,
      # the liaison holds at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "target", to: :target
        map "type", to: :type
        map "validity", to: :validity
      end
    end
  end
end
