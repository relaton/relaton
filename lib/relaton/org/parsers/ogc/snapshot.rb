# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class Ogc
        # One endpoint as it was read: what it is, where it is published, when
        # it was fetched and the digest of what it held, which identifies the
        # reading wherever a record cites it.
        class Feed
          attr_reader :feed, :page, :at, :sha256

          #
          # @param feed [String] the feed, as a record names it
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
          # The feed as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: feed, page: page, at: at, sha256: sha256)
          end
        end

        # One reading of the two registers the site publishes: the records each
        # held by the slug the site gives each page, and the two vocabularies
        # their records state an area by reference into, which a reading takes
        # beside them because the site states an area as the number it gives a
        # term and not as its name.
        class Snapshot
          # One register as it was read: the register itself, the vocabulary its
          # records state an area by, the field a record states those terms in,
          # the names of the terms by the number the site gives them, and the
          # records it held
          Reading = Struct.new(:register, :areas, :taxonomy, :terms, :records,
                               keyword_init: true)

          attr_reader :at, :rows

          #
          # @param swgs [String] the register of the Standards Working Groups
          # @param dwgs [String] the register of the Domain Working Groups
          # @param at [String] when the feeds were fetched
          # @param swg_areas [String] the vocabulary a Standards Working Group
          #   states its area by
          # @param dwg_areas [String] the vocabulary a Domain Working Group
          #   states its area by
          def initialize(swgs, dwgs, at:, swg_areas:, dwg_areas:)
            @at = at
            contents = { "standards-working-gr" => [swgs, swg_areas],
                         "groups" => [dwgs, dwg_areas] }
            @readings = contents.to_h do |type, (register, areas)|
              [type, read(type, register, areas)]
            end
            @rows = rows_of(@readings.values)
          end

          #
          # The reading a record was read in, by the post type it states
          #
          # @param row [Hash] one record of a register
          # @return [Relaton::Org::Parsers::Ogc::Snapshot::Reading]
          def reading_of(row)
            @readings.fetch(row["type"])
          end

          #
          # The feed a record names, by the name it gives it
          #
          # @param name [String] the feed, as a record names it
          # @return [Relaton::Org::Parsers::Ogc::Feed, nil]
          def feed_of(name)
            feeds.find { |feed| feed.feed == name }
          end

          #
          # The sources of the facts a record states: the register it was read
          # from, then the vocabulary its area was read through
          #
          # @param row [Hash] one record of a register
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources_of(row)
            reading = reading_of(row)
            [reading.register, reading.areas].map(&:source)
          end

          #
          # The names of the terms of the area of a record, in the order it
          # states them. A term the reading held no name for is not stated: the
          # record states an area by a name and never by the number the site
          # gives the term.
          #
          # @param row [Hash] one record of a register
          # @return [Array<String>]
          def area_names_of(row)
            reading = reading_of(row)
            (row[reading.taxonomy] || []).filter_map do |number|
              reading.terms[number]
            end
          end

          private

          def feeds
            @readings.values.flat_map do |reading|
              [reading.register, reading.areas]
            end
          end

          # The records of the two registers by the slug the site gives each
          def rows_of(readings)
            readings.each_with_object({}) do |reading, rows|
              reading.records.each { |row| rows[row["slug"]] = row }
            end
          end

          def read(type, register, areas)
            shape = REGISTERS.fetch(type)
            Reading.new(
              register: Feed.new(shape[:feed], shape[:page], register, at: at),
              areas: Feed.new(shape[:areas], shape[:areas_page], areas, at: at),
              taxonomy: shape[:taxonomy],
              terms: terms_in(areas),
              records: records_in(register),
            )
          end

          # The names of the terms of a vocabulary by the number the site gives
          # each
          def terms_in(content)
            records_in(content).to_h { |term| [term["id"], term["name"]] }
          end

          # The records a content holds: a register's, or a vocabulary's
          def records_in(content)
            JSON.parse(content)
          end
        end
      end
    end
  end
end
