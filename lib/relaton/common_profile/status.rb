# frozen_string_literal: true

module Relaton
  module CommonProfile
    # One assignment of a status to an organization in the organizational
    # register of relaton, over the interval the status held. The
    # assignment is an extension of the profile's Organization that the
    # register states with the member prefixed +relaton:+; a consumer of
    # the profile that does not know the extension ignores it.
    #
    # The certainty of an assignment states whether the body stated the
    # status itself (stated) or the register read it out of what the body
    # publishes (inferred).
    class Status < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Status" }

      # The status the organization is assigned, in the vocabulary of the
      # register. A value is present in every status assignment.
      #
      # @return [String, nil]
      attribute :value, :string, required: true

      # The interval the status held for. Where the validity is absent, the
      # status applies at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      # Whether the body stated the status itself or the register inferred
      # it.
      #
      # @return [String, nil]
      attribute :certainty, :string, values: %w[stated inferred]

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "value", to: :value
        map "validity", to: :validity
        map "certainty", to: :certainty
      end
    end
  end
end
