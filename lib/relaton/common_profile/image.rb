# frozen_string_literal: true

module Relaton
  module CommonProfile
    # An image of the profile -- a logo of an organization, for example --
    # referred to by its URI, with the media type of the image where it is
    # stated.
    class Image < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Image" }

      # The URI of the image. A URI is present in every image.
      #
      # @return [String, nil]
      attribute :uri, :string, required: true

      # The media type of the image, as specified in RFC 6838.
      #
      # @return [String, nil]
      attribute :media_type, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "uri", to: :uri
        map "mediaType", to: :media_type
      end
    end
  end
end
