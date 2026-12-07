# frozen_string_literal: true

module Relaton
  module CommonProfile
    # The period during which the information that carries it applies. The
    # validFrom is the date and time at which the information starts to
    # apply, and the validTo is the date and time at which it ceases to
    # apply, each as a representation of ISO 8601. A validity whose validTo
    # is absent states that the information applies until the resource that
    # carries it ceases to exist.
    class Validity < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Validity" }

      # The date and time at which the information starts to apply, as a
      # representation of ISO 8601. A date and time is present in every
      # validity.
      #
      # @return [String, nil]
      attribute :valid_from, :string, required: true

      # The date and time at which the information ceases to apply, as a
      # representation of ISO 8601.
      #
      # @return [String, nil]
      attribute :valid_to, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "validFrom", to: :valid_from
        map "validTo", to: :valid_to
      end
    end
  end
end
