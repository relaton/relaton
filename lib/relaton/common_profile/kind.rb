# frozen_string_literal: true

module Relaton
  module CommonProfile
    # What an organization is, in its own body's words and in the shared
    # vocabulary of the organizational register of relaton: the body's own
    # term for the kind of unit it is, the shared concept that term maps to,
    # and how long the kind stands. The kind is an extension of the profile's
    # Organization that the register states with the member prefixed
    # +relaton:+; a consumer of the profile that does not know the extension
    # ignores it.
    class Kind < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Kind" }

      # The body's own term for the kind of unit the organization is, such as
      # "Technical committee".
      #
      # @return [String, nil]
      attribute :concept, :string

      # The shared concept the body's term maps to in the kinds scheme of the
      # register, such as technical-committee.
      #
      # @return [String, nil]
      attribute :shared, :string

      # How long the kind stands: standing, period-bound or time-bound.
      #
      # @return [String, nil]
      attribute :duration, :string

      # The scheme the body's own term belongs to, which is the body itself.
      #
      # @return [String, nil]
      attribute :scheme, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "concept", to: :concept
        map "shared", to: :shared
        map "duration", to: :duration
        map "scheme", to: :scheme
      end
    end
  end
end
