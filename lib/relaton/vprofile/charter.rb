# frozen_string_literal: true

module Relaton
  module VProfile
    # The charter a unit of the organizational register of relaton works
    # under, over the period it applied. The charter is a document, which
    # the profile states no class for: the entry is an extension of the
    # profile's Organization that the register states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know
    # the extension ignores it.
    class Charter < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Charter" }

      # The document the charter is. A document is present in every
      # charter.
      #
      # @return [DocumentRef, nil]
      attribute :document, DocumentRef, required: true

      # The period the charter applied for. Where the validity is absent,
      # it applies at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "document", to: :document
        map "validity", to: :validity
      end
    end
  end
end
