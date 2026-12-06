# frozen_string_literal: true

require "tmpdir"
require "fileutils"

# The registers the index and query specs load: the three reference instances
# of relaton/relaton#669 as the register holds them, one YAML file per unit,
# and a small built set for the behaviour a register shows that one record
# cannot — two registers holding one unit, a parentage of six, a rename with
# two status assignments, a succession of events, and a parentage that states
# a unit nothing states.
module Relaton
  module Org
    module RegisterSpecHelpers
      REFERENCE_INSTANCES = %w[cie-jtc-08 bipm-cctf itu-sg-21].freeze

      JTC1_NOTATION = "ISO/IEC JTC 1"
      JTC8_NOTATION = "JTC 08 (D1/D2/D3/D4/D6/D8)"

      # The units the built set holds, keyed by the file each is written to.
      # Every fact in them is read from the reference instances and the
      # research the register was generated from; the identifiers are the
      # bodies' own.
      BUILT_RECORDS = {
        "iso-tc-1" => <<~YAML,
          ---
          id: https://relaton.org/units/iso/tc/1
          sdo:
            ref: https://www.iso.org
            name: ISO
          kind:
            scheme: iso
            concept: Technical committee
            shared: technical-committee
            duration: standing
          identifiers:
          - scheme: iso-reference
            notation: ISO/TC 1
            canonical: true
          names:
          - language: en
            text: Screw threads
          status:
          - status: active
            valid:
              from: '1947'
            source:
              feed: iso-open-data
              at: '2026-12-06'
            certainty: stated
          secretariats:
          - organization:
              ref: https://relaton.org/orgs/iso/2064
              abbreviation: BSI
        YAML
        "iso-sc-2" => <<~YAML,
          ---
          id: https://relaton.org/units/iso/tc/1/sc/2
          sdo:
            ref: https://www.iso.org
            name: ISO
          kind:
            scheme: iso
            concept: Subcommittee
            shared: subcommittee
            duration: standing
          identifiers:
          - scheme: iso-reference
            notation: ISO/TC 1/SC 2
            canonical: true
          names:
          - language: en
            text: Dimensional and geometric product specification and verification
          status:
          - status: active
            certainty: stated
          parents:
          - unit:
              ref: https://relaton.org/units/iso/tc/1
              scheme: iso-reference
              notation: ISO/TC 1
        YAML
        "iso-wg-3" => <<~YAML,
          ---
          id: https://relaton.org/units/iso/tc/1/sc/2/wg/3
          sdo:
            ref: https://www.iso.org
            name: ISO
          kind:
            scheme: iso
            concept: Working group
            shared: working-group
            duration: time-bound
          identifiers:
          - scheme: iso-reference
            notation: ISO/TC 1/SC 2/WG 3
            canonical: true
          status:
          - status: active
            certainty: stated
          parents:
          - unit:
              ref: https://relaton.org/units/iso/tc/1/sc/2
              scheme: iso-reference
              notation: ISO/TC 1/SC 2
        YAML
        "iso-jtc-1" => <<~YAML,
          ---
          id: https://relaton.org/units/iso/45020
          sdo:
            ref: https://www.iso.org
            name: ISO
          kind:
            scheme: iso
            concept: Joint technical committee
            shared: joint-technical-committee
            duration: standing
          identifiers:
          - scheme: iso-reference
            notation: #{JTC1_NOTATION}
            canonical: true
          - scheme: iso-id
            notation: '45020'
          names:
          - language: en
            text: Information technology
          status:
          - status: active
            source:
              feed: iso-open-data
              at: '2026-12-06'
            certainty: stated
          parents:
          - organization:
              ref: https://relaton.org/orgs/iso
              abbreviation: ISO
          - organization:
              ref: https://relaton.org/orgs/iec
              abbreviation: IEC
          secretariats:
          - organization:
              ref: https://relaton.org/orgs/iso/2188
              abbreviation: ANSI
        YAML
        "iec-jtc-1" => <<~YAML,
          ---
          id: https://relaton.org/units/iec/3387
          sdo:
            ref: https://www.iec.ch
            name: IEC
          kind:
            scheme: iec
            concept: Joint technical committee
            shared: joint-technical-committee
            duration: standing
          identifiers:
          - scheme: iec-reference
            notation: #{JTC1_NOTATION}
            canonical: true
          - scheme: iso-reference
            notation: #{JTC1_NOTATION}
          - scheme: iec-org-id
            notation: '3387'
          names:
          - language: en
            text: Information technology
          status:
          - status: active
            source:
              feed: iec-committee-list
              at: '2026-12-06'
            certainty: stated
          parents:
          - organization:
              ref: https://relaton.org/orgs/iso
              abbreviation: ISO
          - organization:
              ref: https://relaton.org/orgs/iec
              abbreviation: IEC
        YAML
        "bipm-renamed" => <<~YAML,
          ---
          id: https://relaton.org/units/bipm/renamed
          sdo:
            ref: https://www.bipm.org
            name: BIPM
          kind:
            scheme: bipm
            concept: Consultative Committee
            shared: technical-committee
            duration: standing
          identifiers:
          - scheme: bipm-abbreviation
            notation: UNIT-OLD
            valid:
              from: '1956'
              to: '1997'
          - scheme: bipm-abbreviation
            notation: UNIT-NEW
            valid:
              from: '1997'
          names:
          - language: en
            text: Unit before the renaming
            valid:
              from: '1956'
              to: '1997'
          - language: en
            text: Unit after the renaming
            valid:
              from: '1997'
          status:
          - status: dormant
            valid:
              from: '1956'
              to: '1990'
            certainty: inferred
          - status: active
            period: 2023-2027
            valid:
              from: '1990'
            source:
              feed: bipm-pages
              at: '2026-12-06'
            certainty: stated
          members:
          - member:
              ref: https://relaton.org/orgs/bipm/lne
              abbreviation: LNE
            role: p-member
            valid:
              from: '2000'
              to: '2010'
          posts:
          - role: chair
            holder:
              name: Dr A. Chair
            term:
              from: '2005'
              to: '2015'
          events:
          - type: renaming
            date: '1997'
            decidedBy:
              name: CIPM
            certainty: stated
          - type: formation
            date: '1956'
            certainty: stated
          - type: charter
            certainty: stated
        YAML
        "cen-old-wg" => <<~YAML,
          ---
          id: https://relaton.org/units/cen/old
          sdo:
            ref: https://www.cencenelec.eu
            name: CEN
          kind:
            scheme: cen
            concept: Working Group
            shared: working-group
            duration: time-bound
          identifiers:
          - scheme: cen-reference
            notation: CEN/TC 99/WG 1
            canonical: true
          status:
          - status: concluded
            valid:
              from: '2017-06-14'
            source:
              feed: cen-apex-register-disbanded
              at: '2026-12-06'
            certainty: stated
          parents:
          - organization:
              ref: https://relaton.org/orgs/cen
              abbreviation: CEN
          events:
          - type: replacement
            date: '2017-06-14'
            decidedBy:
              name: CEN Technical Board
            successors:
            - scheme: cen-reference
              notation: CEN/TC 99
            certainty: stated
        YAML
        "cen-new-wg" => <<~YAML,
          ---
          id: https://relaton.org/units/cen/new
          sdo:
            ref: https://www.cencenelec.eu
            name: CEN
          kind:
            scheme: cen
            concept: Technical Committee
            shared: technical-committee
            duration: standing
          identifiers:
          - scheme: cen-reference
            notation: CEN/TC 99
            canonical: true
          status:
          - status: active
            certainty: stated
          parents:
          - organization:
              ref: https://relaton.org/orgs/cen
              abbreviation: CEN
        YAML
        "ogc-inferred" => <<~YAML,
          ---
          id: https://relaton.org/units/ogc/inferred
          sdo:
            ref: https://www.ogc.org
            name: Open Geospatial Consortium
          kind:
            scheme: ogc
            concept: Standards Working Group
            shared: standards-working-group
            duration: standing
          identifiers:
          - scheme: ogc-slug
            notation: ogc-inferred-swg
            canonical: true
          status:
          - status: active
            certainty: inferred
          parents:
          - organization:
              ref: https://relaton.org/orgs/ogc/tc
              abbreviation: TC
        YAML
        "amb-one" => <<~YAML,
          ---
          id: https://relaton.org/units/amb/one
          sdo:
            ref: https://www.example.org
            name: Amb
          kind:
            scheme: amb
            concept: Committee
            shared: committee
          identifiers:
          - scheme: amb-reference
            notation: SHARED
            canonical: true
        YAML
        "amb-two" => <<~YAML,
          ---
          id: https://relaton.org/units/amb/two
          sdo:
            ref: https://www.example.org
            name: Amb
          kind:
            scheme: amb
            concept: Committee
            shared: committee
          identifiers:
          - scheme: amb-other
            notation: SHARED
            canonical: true
        YAML
        "cie-division-1" => <<~YAML,
          ---
          id: https://relaton.org/units/cie/division/1
          sdo:
            ref: https://www.cie.co.at
            name: CIE
          kind:
            scheme: cie
            concept: Division
            shared: division
            duration: standing
          identifiers:
          - scheme: cie-division
            notation: '1'
            canonical: true
          status:
          - status: active
            certainty: inferred
          parents:
          - unit:
              ref: https://relaton.org/units/cie
              scheme: cie-body
              notation: CIE
        YAML
      }.freeze

      # The register the reference instances and the built set make together
      BUILT_REGISTER = BUILT_RECORDS.merge(
        REFERENCE_INSTANCES.to_h do |name|
          ["#{name}.yaml",
           File.read("fixtures/#{name}.yml", encoding: "UTF-8")]
        end,
      ).freeze

      # The constants are read through these: a module included for its
      # methods does not bring its constants into the examples' scope
      def built_register
        BUILT_REGISTER
      end

      def built_records
        BUILT_RECORDS
      end

      def jtc1_notation
        JTC1_NOTATION
      end

      def jtc8_notation
        JTC8_NOTATION
      end

      # Writes the records given as one YAML file per unit into a directory
      # that lasts for the block, the layout the register holds
      def in_register_dir(records)
        Dir.mktmpdir("relaton-org-index") do |dir|
          records.each do |name, yaml|
            File.write(File.join(dir, "#{name}.yaml"), yaml)
          end
          yield dir
        end
      end

      # The unit whose identifier carries the notation given
      def record_with_notation(records, notation)
        records.find do |record|
          record.identifiers.any? do |identifier|
            identifier.notation == notation
          end
        end
      end
    end
  end
end

RSpec.configure do |config|
  config.include Relaton::Org::RegisterSpecHelpers
end
