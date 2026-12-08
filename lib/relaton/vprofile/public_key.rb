# frozen_string_literal: true

module Relaton
  module VProfile
    # A cryptographic public key that the subject of a profile publishes,
    # so that a party is able to encrypt a message to the subject or to
    # verify a message of the subject. The key is published at a URI,
    # carried as the key itself in the form its media type names, or both.
    # A private key is never carried by a profile.
    class PublicKey < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "PublicKey" }

      # The URI at which the key is published.
      #
      # @return [String, nil]
      attribute :uri, :string

      # The media type of the key, as specified in RFC 6838.
      #
      # @return [String, nil]
      attribute :media_type, :string

      # The key itself, encoded in the form that the media type names.
      #
      # @return [String, nil]
      attribute :data, :string

      # The use for which the key is published, such as encryption or
      # signature.
      #
      # @return [String, nil]
      attribute :kind, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "uri", to: :uri
        map "mediaType", to: :media_type
        map "data", to: :data
        map "kind", to: :kind
      end

      # The validation errors of the key, over the errors of the
      # attributes: the key is invalid where it states neither the URI it
      # is published at nor the key itself, which clause 6 of the profile
      # forbids.
      #
      # @param register [Symbol, nil] the lutaml-model register of the run
      # @return [Array<StandardError>]
      def collect_validation_errors(register)
        errors = super
        return errors if uri || data

        errors << Error.new(
          "a public key states at least one of uri and data",
        )
        errors
      end
    end
  end
end
