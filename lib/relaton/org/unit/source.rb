# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # Where a record's facts were read: the feed or the page, when it was
      # fetched, and the digest of what it held then.
      class Source < Lutaml::Model::Serializable
        attribute :feed, :string
        attribute :page, :string
        attribute :at, :string, pattern: DATE_PATTERN
        attribute :sha256, :string, pattern: /\A[0-9a-f]{64}\z/

        xml do
          root "source"

          map_element "feed", to: :feed
          map_element "page", to: :page
          map_element "at", to: :at
          map_element "sha256", to: :sha256
        end

        key_value do
          map "feed", to: :feed
          map "page", to: :page
          map "at", to: :at
          map "sha256", to: :sha256
        end
      end
    end
  end
end
