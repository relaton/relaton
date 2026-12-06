# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class Ietf
        # One reading of the register: the groups it held by the reference the
        # datatracker gives each, when it was fetched, the digest of what it
        # held and of the two vocabularies it read a state and a type by, and
        # the events and the roles it read for the groups whose history and
        # whose people it read. The datatracker states a group's state and its
        # type as references into vocabularies of its own, and dates a change of
        # state only in the events of the group, so a reading holds all of them.
        #
        # The groups a reading sets aside are the rows the exclusions scheme
        # holds as not units: the body itself, the standards organizations the
        # datatracker holds a liaison to, the operators and the functions a
        # document has. A group whose type no scheme knows is a unit, and its
        # record reports the type.
        class Snapshot
          # One query of the events or the roles of a group, as it was read
          Reading = Struct.new(:feed, :url, :sha256, :records,
                               keyword_init: true)

          attr_reader :at, :sha256, :rows, :unit_rows, :set_aside

          # A reading takes five feeds where the ISO reader takes one
          # rubocop:disable Metrics/ParameterLists

          #
          # @param content [String] the register, a page of it, or its records
          # @param at [String] when the feeds were fetched
          # @param states [String] the vocabulary a state is stated by
          # @param types [String] the vocabulary a type is stated by
          # @param events [Array<String>] the events of the groups whose history
          #   was read, one content per query
          # @param roles [Array<String>] the roles of the groups whose people
          #   were read, one content per query
          def initialize(content, at:, states:, types:, events: [], roles: [])
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
            @rows = rows_in(content)
            @state_names = state_names_in(states)
            @types = types_in(types)
            @vocabularies = vocabularies_in(states, types)
            @events = readings_in(events, EVENTS, EVENTS_URL)
            @roles = readings_in(roles, ROLES, ROLES_URL)
            @unit_rows, @set_aside = units_in(@rows.values)
          end
          # rubocop:enable Metrics/ParameterLists

          #
          # The register as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: FEED, page: FEED_URL, at: at,
                             sha256: sha256)
          end

          #
          # The sources of the facts a record states: the register, the two
          # vocabularies, then the events and the roles of its group where they
          # were read
          #
          # @param row [Hash] one group of the register
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources_of(row)
            [source] + @vocabularies +
              readings_of(row).map { |reading| source_of(reading, row) }
          end

          #
          # The datatracker's own name for a state the register states by
          # reference, and the slug of the reference where the vocabulary it
          # read holds no name for it
          #
          # @param reference [String] the reference the register states
          # @return [String]
          def state_name_of(reference)
            slug = slug_of(reference)
            @state_names.fetch(slug, slug)
          end

          #
          # The datatracker's own value for the kind of a group: the slug of the
          # type it states, which the kinds scheme holds as the abbreviation of
          # its term, and where the scheme does not know the type, the acronym,
          # because the datatracker types the IESG and the IAB as the IETF
          # itself. Where the scheme knows neither, the type is the value the
          # record carries and reports
          #
          # @param row [Hash] one group of the register
          # @return [String]
          def kind_term_of(row)
            slug = slug_of(row["type"])
            return slug if Schemes.known?(:kinds, SCHEME, slug)
            return row["acronym"] if Schemes.known?(:kinds, SCHEME,
                                                    row["acronym"])

            slug
          end

          #
          # The acronym of the group a record states a unit is under: the
          # register holds every group it states as a parent, a unit of the body
          # or not
          #
          # @param row [Hash] one group of the register
          # @return [String, nil]
          def parent_acronym_of(row)
            rows.dig(row["parent"], "acronym")
          end

          #
          # The events of the group, one per event: the datatracker states a
          # change of state in two endpoints, and the one that is the change of
          # state names the state it set
          #
          # @param row [Hash] one group of the register
          # @return [Array<Hash>]
          def events_of(row)
            @events.fetch(row["resource_uri"], []).flat_map(&:records)
              .group_by { |record| record["id"] }.values
              .map { |copies| stated_copy_of(copies) }
          end

          #
          # The roles the datatracker states a person holds in the group
          #
          # @param row [Hash] one group of the register
          # @return [Array<Hash>]
          def roles_of(row)
            @roles.fetch(row["resource_uri"], []).flat_map(&:records)
          end

          #
          # The slug of a reference into one of the datatracker's vocabularies,
          # or of a group, a document or a person: the last segment of the path
          # it states
          #
          # @param reference [String, nil] the reference the register states
          # @return [String, nil]
          def slug_of(reference)
            reference.to_s[%r{/([^/]+)/\z}, 1]
          end

          #
          # The absolute URI of a reference the register states as a path
          #
          # @param reference [String] the reference the register states
          # @return [String]
          def url_of(reference)
            "#{BASE}#{reference}"
          end

          private

          #
          # Whether a group is a unit of the register: the kinds scheme holds
          # the type it states, or the acronym where the datatracker types it as
          # the body itself, and where the scheme holds neither, the exclusions
          # scheme says whether the row is a unit at all
          #
          # @param row [Hash] one group of the register
          # @return [Boolean]
          def unit?(row)
            Schemes.known?(:kinds, SCHEME, kind_term_of(row)) ||
              !excluded?(row)
          end

          # Whether the exclusions scheme holds the type of a group as a row
          # that is not a unit: it holds the type by the two names the
          # datatracker's vocabulary gives it, and by its slug where that is the
          # same word
          def excluded?(row)
            terms_of_type(row).any? { |term| Schemes.excluded?(SCHEME, term) }
          end

          def terms_of_type(row)
            slug = slug_of(row["type"])
            type = @types[slug]
            [slug, type && type["name"], type && type["verbose_name"]].compact
          end

          # The groups of the register by the reference the datatracker gives
          # each, in the order the register states them
          def rows_in(content)
            records_in(content).to_h do |row|
              [row["resource_uri"], row]
            end
          end

          # The names of the states by the slug of each
          def state_names_in(content)
            records_in(content).to_h do |name|
              [name["slug"], name["name"]]
            end
          end

          # The types by the slug of each, with the two names each states
          def types_in(content)
            records_in(content).to_h { |name| [name["slug"], name] }
          end

          # The two vocabularies as the sources of what a record reads through
          # them
          def vocabularies_in(states, types)
            [[STATES, STATES_URL, states],
             [TYPES, TYPES_URL, types]].map do |feed, url, read|
              Unit::Source.new(feed: feed, page: url, at: at,
                               sha256: Digest::SHA256.hexdigest(read))
            end
          end

          # The rows of the register that are units of the body, and the
          # acronyms of those the reading set aside as not units
          def units_in(rows)
            units, set_aside = rows.partition { |row| unit?(row) }
            [units, set_aside.map { |row| row["acronym"] }]
          end

          # The records a content holds: a page of the datatracker's, with the
          # count it states of them, or the records themselves
          def records_in(content)
            read = JSON.parse(content)
            read.is_a?(Hash) ? read["objects"] : read
          end

          # The queries of the events or the roles of the groups a reading read
          # them for, by the group the datatracker states them of, each with the
          # digest of the content it was read from
          def readings_in(contents, feed, url)
            contents.each_with_object({}) do |content, readings|
              reading = reading_in(content, feed, url)
              groups_of(reading).each do |group|
                (readings[group] ||= []) << reading
              end
            end
          end

          # The groups a query states its records of
          def groups_of(reading)
            reading.records.map { |record| record["group"] }.uniq
          end

          def reading_in(content, feed, url)
            Reading.new(feed: feed, url: url, records: records_in(content),
                        sha256: Digest::SHA256.hexdigest(content))
          end

          # The queries a reading read of the events and the roles of one group
          def readings_of(row)
            [@events, @roles].flat_map do |readings|
              readings.fetch(row["resource_uri"], [])
            end
          end

          # The copy of an event that names the state it set, where the
          # datatracker states one of them so
          def stated_copy_of(copies)
            copies.find { |copy| copy["state"] } || copies.first
          end

          # The source of a query of one group's events or roles, which the
          # datatracker filters by the number it gives the group
          def source_of(reading, row)
            Unit::Source.new(feed: reading.feed, at: at,
                             page: format(reading.url,
                                          id: slug_of(row["resource_uri"])),
                             sha256: reading.sha256)
          end
        end
      end
    end
  end
end
