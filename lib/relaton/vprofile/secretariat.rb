# frozen_string_literal: true

module Relaton
  module VProfile
    # The secretariat of a unit of the organizational register of relaton:
    # the organization that holds it. The secretariat is an office of an
    # organization, which the profile states no class for: the entry is an
    # extension of the profile's Organization that the register states
    # with the member prefixed +relaton:+; a consumer of the profile that
    # does not know the extension ignores it.
    class Secretariat < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Secretariat" }

      # The organization that holds the secretariat. An organization is
      # present in every secretariat.
      #
      # @return [Agent, nil]
      attribute :organization, Agent, required: true

      # The period the organization holds the secretariat for. Where the
      # validity is absent, it holds it at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "organization", to: :organization
        map "validity", to: :validity
      end
    end
  end
end
