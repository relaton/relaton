# frozen_string_literal: true

require "digest"
require "json"

module Relaton
  module Org
    module Parsers
      class Iec
        # One reading of the list: the rows it held by the reference the list
        # gives each, when it was read, and the digest of what it held, which
        # identifies the snapshot wherever a record cites it. The list states a
        # unit in the table of current committees by the internal identifier its
        # dashboard link carries and in the disbanded table by its reference
        # alone, and a remark names the units it mentions in more than one
        # spelling, so a reading holds the forms a reference is written in.
        class Snapshot
          # The references a remark writes after the preposition that governs
          # them, as the list writes the units a disbanded one became or whose
          # work taken over: one reference or two joined by and, and nothing of
          # the prose around them, which is lowercase
          GOVERNED = /(?:into|by|to)\s+((?:[A-Z0-9][\w\/]*\s*(?:and\s+)?)+)/

          attr_reader :at, :sha256, :rows

          #
          # @param content [String] the rows of the list, a JSON array
          # @param at [String] when the list was read
          def initialize(content, at:)
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
            @rows = JSON.parse(content)
          end

          #
          # The list as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: FEED, page: LIST_URL, at: at,
                             sha256: sha256)
          end

          #
          # The part of the register URI of a unit that is its own: the internal
          # identifier the list gives it, else its reference in the form a URI
          # path holds
          #
          # @param reference [String] the reference as the list prints it
          # @return [String]
          def id_of(reference)
            row = row_of(reference)
            row && row["id"] ? row["id"] : slug_of(reference)
          end

          #
          # A unit as another record names it: its register URI and the
          # reference the list gives it
          #
          # @param reference [String] the reference as the list prints it
          # @return [Relaton::Org::Unit::UnitRef]
          def unit_ref_of(reference)
            Unit::UnitRef.new(
              ref: format(UNITS, id: id_of(reference)),
              scheme: REFERENCE_SCHEME, notation: reference
            )
          end

          #
          # The units a remark names as the successors of a unit, kept where the
          # list states a row for them: a body a remark mentions in prose is
          # then not a successor, and the unit the remark is of is not either
          #
          # @param remark [String] the remark of a row of the disbanded table
          # @param reference [String] the reference of the unit the row is of
          # @return [Array<String>] the references of the successors
          def successors_in(remark, reference)
            remark.scan(GOVERNED).flat_map do |(phrase)|
              phrase.split(/\s+and\s+/).filter_map do |part|
                references[part.strip.delete(" ")]
              end
            end.uniq.reject { |found| found == reference }
          end

          #
          # The reference of every row, by every form a remark writes it in
          #
          # @return [Hash{String => String}]
          def references
            @references ||= rows.each_with_object({}) do |row, index|
              forms_of(row).each { |form| index[form] = row["reference"] }
            end
          end

          private

          def row_of(reference)
            @rows_by_reference ||= rows.to_h { |row| [row["reference"], row] }
            @rows_by_reference[reference]
          end

          # The forms a remark writes the reference of a row in: as the list
          # prints it, without the bodies a joint committee is of, with the body
          # the row is under before it, and with the SC the CISPR subcommittees
          # are written with; in each, without the spaces a remark may leave out
          def forms_of(row)
            [row["reference"], bare_of(row["reference"]), prefixed_of(row),
             sc_of(row["reference"])].compact.map { |form| form.delete(" ") }
              .uniq
          end

          def bare_of(reference)
            bare = reference.sub(/\A(?:ISO\/IEC |IEC\/ISO )/, "")
            bare unless bare == reference
          end

          def prefixed_of(row)
            "#{row['parent']}/#{row['reference']}" if row["parent"]
          end

          def sc_of(reference)
            "SC #{reference}" if reference.start_with?("CIS/")
          end

          # The form the reference of a unit the list gives no internal
          # identifier for takes in a URI path
          def slug_of(reference)
            reference.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
          end
        end
      end
    end
  end
end
