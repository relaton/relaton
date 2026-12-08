# frozen_string_literal: true

module Relaton
  module VProfile
    # A document a record of the organizational register of relaton cites
    # without holding it: the decision an event names, the charter a unit
    # works under. Resolved to a bibliographic item by the caller that
    # holds the register.
    #
    # The class is an extension of the profile that the register states
    # within the members prefixed +relaton:+; a consumer of the profile
    # that does not know the extension ignores it.
    class DocumentRef < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "DocumentRef" }

      # The URI of the document.
      #
      # @return [String, nil]
      attribute :ref, :string

      # The identifier the citing body gives the document.
      #
      # @return [String, nil]
      attribute :identifier, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "ref", to: :ref
        map "identifier", to: :identifier
      end
    end
  end
end
