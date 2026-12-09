# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class W3c
        # One reading of the register: the pages of references it holds, the
        # responses it read for the groups they name, when it was fetched, and
        # the digest of each response, which the record of the group cites as
        # the source of the facts it states.
        #
        # The register holds every group the body has and no row that is not a
        # unit, so the reading sets none aside: it states one record per
        # response it read, in the order the pages name the groups, and holds
        # the groups it did not read beside them.
        class Snapshot
          # One response the reading read, with the URI the register names the
          # group by and the digest of the content it was read from
          Reading = Struct.new(:href, :row, :sha256, keyword_init: true)

          attr_reader :at, :hrefs, :readings

          #
          # @param pages [Array<String>] the pages of the register, in order
          # @param groups [Array<String>] the response of each group read
          # @param at [String] when the pages and the responses were fetched
          def initialize(pages, groups, at:)
            @at = at
            @pages = pages
            @hrefs = hrefs_in(pages)
            @readings = groups.map { |content| reading_in(content) }
          end

          #
          # The responses of the reading, in the order the pages name the
          # groups, and those the pages do not name behind them
          #
          # @return [Array<Relaton::Org::Parsers::W3c::Snapshot::Reading>]
          def ordered_readings
            held = readings.to_h { |reading| [reading.href, reading] }
            ordered = hrefs.filter_map { |href| held.delete(href) }
            ordered + held.values
          end

          #
          # The groups the pages name whose response the reading did not read
          #
          # @return [Array<String>] their URIs
          def unread
            held = readings.map(&:href)
            hrefs - held
          end

          #
          # The response of a group as the source of the facts its record
          # states
          #
          # @param reading [Relaton::Org::Parsers::W3c::Snapshot::Reading]
          # @return [Relaton::Org::Unit::Source]
          def source_of(reading)
            Unit::Source.new(feed: FEED, page: reading.href, at: at,
                             sha256: reading.sha256)
          end

          #
          # The register as the source of what a pair of snapshots infers: the
          # pages of this one, which state the groups it holds
          #
          # @return [Relaton::Org::Unit::Source]
          def index_source
            Unit::Source.new(feed: FEED, page: INDEX_URL, at: at,
                             sha256: index_sha256)
          end

          #
          # The digest of the pages the reading read, which identifies the
          # snapshot wherever an inferred fact cites it
          #
          # @return [String]
          def index_sha256
            Digest::SHA256.hexdigest(@pages.join("\n"))
          end

          private

          # The references the pages name, in the order the pages name them
          def hrefs_in(pages)
            pages.flat_map { |page| JSON.parse(page) }
              .flat_map { |page| page.dig("_links", "groups") || [] }
              .map { |entry| entry["href"] }
          end

          def reading_in(content)
            row = JSON.parse(content)
            Reading.new(href: row.dig("_links", "self", "href"), row: row,
                        sha256: Digest::SHA256.hexdigest(content))
          end
        end
      end
    end
  end
end
