# frozen_string_literal: true

module Relaton
  module CommonProfile
    # Where one fact of an organization in the organizational register of
    # relaton was read: the feed or the page it was read from, when it was
    # fetched, and the digest of what it held then. The entry is an
    # extension of the profile's Organization that the register states with
    # the member prefixed +relaton:+; a consumer of the profile that does
    # not know the extension ignores it.
    class Source < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Source" }

      # The feed the fact was read from.
      #
      # @return [String, nil]
      attribute :feed, :string

      # The page of the feed the fact was read from.
      #
      # @return [String, nil]
      attribute :page, :string

      # The time the feed was fetched at.
      #
      # @return [String, nil]
      attribute :at, :string

      # The SHA-256 digest of the content the reading read.
      #
      # @return [String, nil]
      attribute :sha256, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "feed", to: :feed
        map "page", to: :page
        map "at", to: :at
        map "sha256", to: :sha256
      end
    end
  end
end
