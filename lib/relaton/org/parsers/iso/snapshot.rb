# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class Iso
        # One reading of the feed: the records it held by the number ISO gives
        # each, when it was fetched, and the digest of what it held, which
        # identifies the snapshot wherever a record cites it.
        class Snapshot
          attr_reader :at, :sha256, :rows

          #
          # @param content [String] the feed, one JSON object per line
          # @param at [String] when the feed was fetched
          def initialize(content, at:)
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
            @rows = content.each_line.filter_map do |line|
              JSON.parse(line) unless line.strip.empty?
            end.to_h { |row| [row["id"], row] }
          end

          #
          # The feed as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: FEED, at: at, sha256: sha256)
          end
        end
      end
    end
  end
end
