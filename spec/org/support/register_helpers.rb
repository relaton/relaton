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

      # The identifier shapes relaton/org-units-data publishes, copied from
      # the records named: OIML's canonical path with the oiml-tc and oiml-sc
      # lookup attributes it derives from it (oiml/tc8.yaml,
      # oiml/tc8-sc1.yaml, oiml/tc10-sc1.yaml, oiml/tc10-p1.yaml), the same
      # designation ISO, IEC and CEN each number for themselves
      # (iso/45432.yaml, iec/1231.yaml, cen/5985.yaml), the ISO and IEC
      # records of the joint committee (iso/45020.yaml, iec/3387.yaml), and
      # the designation ITU-R reuses across periods (itu-r/wp-6b-2019.yaml,
      # itu-r/wp-6b-2023.yaml).
      REGISTER_CASE_RECORDS = {
        "oiml-tc8" => <<~YAML,
          ---
          id: https://relaton.org/units/oiml/tc8
          sdo:
            ref: https://www.oiml.org
            name: OIML
          kind:
            scheme: oiml
            concept: Technical Committee
            shared: technical-committee
            duration: standing
          identifiers:
          - scheme: oiml-tc-path
            notation: TC8
            canonical: true
            path:
            - TC8
          names:
          - language: en
            text: Measurement of quantities of fluids
          parents:
          - unit:
              ref: https://relaton.org/units/oiml/ciml
        YAML
        "oiml-tc8-sc1" => <<~YAML,
          ---
          id: https://relaton.org/units/oiml/tc8-sc1
          sdo:
            ref: https://www.oiml.org
            name: OIML
          kind:
            scheme: oiml
            concept: Subcommittee
            shared: subcommittee
            duration: standing
          identifiers:
          - scheme: oiml-tc-path
            notation: TC8/SC1
            canonical: true
            path:
            - TC8
            - SC1
          - scheme: oiml-tc
            notation: TC8
          - scheme: oiml-sc
            notation: SC1
          names:
          - language: en
            text: Static volume and mass measurement
          parents:
          - unit:
              ref: https://relaton.org/units/oiml/tc8
        YAML
        "oiml-tc10-sc1" => <<~YAML,
          ---
          id: https://relaton.org/units/oiml/tc10-sc1
          sdo:
            ref: https://www.oiml.org
            name: OIML
          kind:
            scheme: oiml
            concept: Subcommittee
            shared: subcommittee
            duration: standing
          identifiers:
          - scheme: oiml-tc-path
            notation: TC10/SC1
            canonical: true
            path:
            - TC10
            - SC1
          - scheme: oiml-tc
            notation: TC10
          - scheme: oiml-sc
            notation: SC1
          names:
          - language: en
            text: Pressure balances
          parents:
          - unit:
              ref: https://relaton.org/units/oiml/tc10
        YAML
        "oiml-tc10-p1" => <<~YAML,
          ---
          id: https://relaton.org/units/oiml/tc10-p1
          sdo:
            ref: https://www.oiml.org
            name: OIML
          kind:
            scheme: oiml
            concept: Project Group
            shared: project-group
            duration: time-bound
          identifiers:
          - scheme: oiml-tc-path
            notation: TC10/p1
            canonical: true
            path:
            - TC10
            - p1
          - scheme: oiml-tc
            notation: TC10
          names:
          - language: en
            text: Tyre pressure gauges
          parents:
          - unit:
              ref: https://relaton.org/units/oiml/tc10
        YAML
        "iso-45432" => <<~YAML,
          ---
          id: https://relaton.org/units/iso/45432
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
          - scheme: iso-id
            notation: '45432'
          names:
          - language: en
            text: Screw threads
          - language: fr
            text: Filetages
        YAML
        "iec-1231" => <<~YAML,
          ---
          id: https://relaton.org/units/iec/1231
          sdo:
            ref: https://www.iec.ch
            name: IEC
          kind:
            scheme: iec
            concept: Technical committee
            shared: technical-committee
            duration: standing
          identifiers:
          - scheme: iec-reference
            notation: TC 1
            canonical: true
          - scheme: iec-org-id
            notation: '1231'
          names:
          - language: en
            text: Terminology
        YAML
        "cen-5985" => <<~YAML,
          ---
          id: https://relaton.org/units/cen/5985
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
            notation: CEN/TC 1
            canonical: true
          - scheme: cen-org-id
            notation: '5985'
          names:
          - language: en
            text: Oil and gas pipelines; pipe requirements
        YAML
        "iso-45020" => <<~YAML,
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
            notation: ISO/IEC JTC 1
            canonical: true
          - scheme: iso-id
            notation: '45020'
          names:
          - language: en
            text: Information technology
        YAML
        "iec-3387" => <<~YAML,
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
            notation: ISO/IEC JTC 1
            canonical: true
          - scheme: iso-reference
            notation: ISO/IEC JTC 1
          - scheme: iec-org-id
            notation: '3387'
          names:
          - language: en
            text: Information technology
        YAML
        "itu-r-wp-6b-2019" => <<~YAML,
          ---
          id: https://relaton.org/units/itu-r/wp-6b-2019
          sdo:
            ref: https://www.itu.int
            name: ITU
          kind:
            scheme: itu
            concept: Working Party
            shared: working-party
            duration: period-bound
          identifiers:
          - scheme: itu-r-wp
            notation: WP 6B
          names:
          - language: en
            text: Production, processing, archiving and exchange of baseband
              signals for broadcasting
          abbreviations:
          - language: en
            text: WP 6B
          status:
          - status: concluded
            source:
              feed: itu-r-disbanded-groups
              page: https://www.itu.int/en/ITU-R/study-groups/Pages/Disbanded-Groups.aspx
              at: '2026-12-06T07:16:06Z'
              sha256: fbe175a4139eb07dc1fb731aad3c73982573b4401b209bbffe2c6eb4b2fb47e7
            certainty: stated
          parents:
          - unit:
              ref: https://relaton.org/units/itu-r/sg6
        YAML
        "itu-r-wp-6b-2023" => <<~YAML,
          ---
          id: https://relaton.org/units/itu-r/wp-6b-2023
          sdo:
            ref: https://www.itu.int
            name: ITU
          kind:
            scheme: itu
            concept: Working Party
            shared: working-party
            duration: period-bound
          identifiers:
          - scheme: itu-r-wp
            notation: WP 6B
          names:
          - language: en
            text: Broadcast service assembly and access
            valid:
              from: '2023'
              to: '2027'
          abbreviations:
          - language: en
            text: WP 6B
          status:
          - status: active
            period: 2023-2027
            valid:
              from: '2023'
              to: '2027'
            source:
              feed: itu-r-studygroups
              page: https://www.itu.int/en/ITU-R/study-groups/rsg6
              at: '2026-12-06T07:16:06Z'
              sha256: c8a190bcb7cec7738cbf587d79fa592fbd918e14083bdbce06411d28fe8cbd28
            certainty: stated
          parents:
          - unit:
              ref: https://relaton.org/units/itu-r/sg6
        YAML
      }.freeze

      # The constants are read through these: a module included for its
      # methods does not bring its constants into the examples' scope
      def built_register
        BUILT_REGISTER
      end

      def built_records
        BUILT_RECORDS
      end

      def register_cases
        REGISTER_CASE_RECORDS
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
