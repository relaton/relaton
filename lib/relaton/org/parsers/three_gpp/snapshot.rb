# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class ThreeGpp
        # One reading of the site: the pages it read, each with the group rows
        # it states, the word it states for the status of them and the digest
        # of what it held, and the history of officials of the groups whose
        # officers it read, by the code the page names the group by. The site
        # states a unit's facts as they stand and dates a closure and every
        # term of every post, so a reading holds all of them.
        class Snapshot
          # One page of the site and the group rows it lists
          Reading = Struct.new(:page, :status, :sha256, :rows,
                               keyword_init: true)

          # The history of officials of one group, and the officer rows it
          # states
          History = Struct.new(:page, :code, :sha256, :rows,
                               keyword_init: true)

          attr_reader :at, :sha256, :readings

          #
          # @param pages [Array<String>] the pages read, one content per page
          # @param at [String] when the pages were fetched
          # @param officials [Array<String>] the history of officials of the
          #   groups whose officers were read, one content per page
          def initialize(pages, at:, officials: [])
            @at = at
            @sha256 = Digest::SHA256.hexdigest((pages + officials).join("\n"))
            @readings = pages.map { |content| reading_in(content) }
            @histories = officials.map { |content| history_in(content) }
              .to_h { |history| [history.code, history] }
          end

          #
          # The reading as the source of the facts a record states that no one
          # page of it states alone
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: GROUPS, page: GROUPS_URL, at: at,
                             sha256: sha256)
          end

          #
          # A page of the reading as the source of the facts a record read
          # from it
          #
          # @param reading [Relaton::Org::Parsers::ThreeGpp::Snapshot::Reading]
          # @return [Relaton::Org::Unit::Source]
          def source_of(reading)
            Unit::Source.new(feed: GROUPS, page: reading.page, at: at,
                             sha256: reading.sha256)
          end

          #
          # The history of officials as the source of the posts a record states
          #
          # @param history [Relaton::Org::Parsers::ThreeGpp::Snapshot::History]
          # @return [Relaton::Org::Unit::Source]
          def source_of_history(history)
            Unit::Source.new(feed: OFFICIALS, page: history.page, at: at,
                             sha256: history.sha256)
          end

          #
          # The group rows of every page of the reading, in the order the pages
          # state them, each with the page it was read from
          #
          # @return [Array<Array(Hash, Reading)>]
          def rows
            @rows ||= readings.flat_map do |reading|
              reading.rows.map { |row| [row, reading] }
            end
          end

          #
          # The history of officials of a group, where the reading read it: a
          # group is named by the code its officials page states, and a group
          # whose history was not read holds no post
          #
          # @param row [Hash] one group of a page
          # @return [Relaton::Org::Parsers::ThreeGpp::Snapshot::History, nil]
          def history_of(row)
            @histories[row["code"]]
          end

          #
          # The acronyms of the working groups of a TSG that the reading holds:
          # the page of the closed groups names the destination of a transfer
          # of work as the working groups of a TSG, and states no one of them
          #
          # @param acronym [String] the acronym of the TSG
          # @return [Array<String>]
          def working_groups_of(acronym)
            rows.filter_map do |row, _reading|
              row["acronym"] if row["parent"] == acronym
            end
          end

          private

          def reading_in(content)
            read = JSON.parse(content)
            Reading.new(page: read["page"], status: read["status"],
                        rows: read["groups"] || [],
                        sha256: Digest::SHA256.hexdigest(content))
          end

          def history_in(content)
            read = JSON.parse(content)
            History.new(page: read["page"], code: read["code"],
                        rows: read["officials"] || [],
                        sha256: Digest::SHA256.hexdigest(content))
          end
        end
      end
    end
  end
end
