# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class Oasis
        # One endpoint as it was read: what it is, where it is published, when
        # it was fetched and the digest of what it held, which identifies the
        # reading wherever a record cites it.
        class Feed
          attr_reader :feed, :page, :at, :sha256

          #
          # @param feed [String] the endpoint, as a record names it
          # @param page [String] where it is published
          # @param content [String] what it held
          # @param at [String] when it was fetched
          def initialize(feed, page, content, at:)
            @feed = feed
            @page = page
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
          end

          #
          # The endpoint as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: feed, page: page, at: at, sha256: sha256)
          end
        end

        # One reading of the register the site publishes: the records it held
        # by the number the site gives each, and the two vocabularies its
        # records state a status and a kind by, which a reading takes beside it
        # because a record states both as the numbers the site gives the terms
        # and not as their names.
        class Snapshot
          attr_reader :at, :rows

          #
          # @param content [String] the register
          # @param at [String] when the endpoints were fetched
          # @param statuses [String] the vocabulary a record states its status
          #   by
          # @param types [String] the vocabulary a record states its kind by
          def initialize(content, at:, statuses:, types:)
            @at = at
            @register = Feed.new(FEED, FEED_URL, content, at: at)
            @statuses = Feed.new(STATUSES, STATUSES_URL, statuses, at: at)
            @types = Feed.new(TYPES, TYPES_URL, types, at: at)
            @status_names = names_in(statuses)
            @type_names = names_in(types)
            @rows = records_in(content).to_h { |row| [row["id"].to_s, row] }
          end

          #
          # The register as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            @register.source
          end

          #
          # The page the register is read at, and the digest of what it held
          #
          # @return [String]
          def page
            @register.page
          end

          def sha256
            @register.sha256
          end

          #
          # The sources of the facts a record states: the register, then the
          # two vocabularies it states its status and its kind by
          #
          # @param _row [Hash] one record of the register
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources_of(_row)
            [@register, @statuses, @types].map(&:source)
          end

          #
          # The name the status vocabulary gives the term a record states its
          # status by, where the vocabulary holds it: the register states
          # exactly one
          #
          # @param row [Hash] one record of the register
          # @return [String, nil]
          def status_name_of(row)
            name_of(@status_names, row["committee-status"])
          end

          #
          # The name the kind vocabulary gives the term a record states its
          # kind by, where the vocabulary holds it: the register states at
          # most one
          #
          # @param row [Hash] one record of the register
          # @return [String, nil]
          def type_name_of(row)
            name_of(@type_names, row["project-type"])
          end

          #
          # The status vocabulary as the source of the status a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def status_source
            @statuses.source
          end

          #
          # The kind vocabulary as the source of the kind a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def type_source
            @types.source
          end

          private

          # The name a vocabulary gives the first term a record states
          def name_of(names, numbers)
            (numbers || []).filter_map { |number| names[number] }.first
          end

          # The names of the terms of a vocabulary by the number the site
          # gives each
          def names_in(content)
            records_in(content).to_h { |term| [term["id"], term["name"]] }
          end

          def records_in(content)
            JSON.parse(content)
          end
        end
      end
    end
  end
end
