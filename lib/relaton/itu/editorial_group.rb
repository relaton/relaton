# frozen_string_literal: true

module Relaton
  module Itu
    # The committee subdivision a recommendation's workgroup name names, and
    # the org-units register reference it carries (relaton#681). One
    # implementation for the ITU-T harvester (RecommendationFields) and the
    # sector-aware live path (Scraper), because the register spells a study
    # group's notation per sector: "SG21" under `itu-t-sg`, "SG 1" under
    # `itu-r-sg`, and TSAG by its bare notation alone.
    module EditorialGroup
      REGISTER = "https://relaton.org/units"

      STUDY_GROUP = /Study Group\s*(\d+)/
      TSAG = /TSAG|Telecommunication Standardization Advisory Group/i
      SUBTYPES = { /Advisory Group/ => "tsag", /Study Group/ => "study-group" }.freeze

      module_function

      # @param wg_name [String, nil] the workgroup name as ITU renders it
      # @param bureau [String, nil] the sector letter, "T" or "R"
      # @return [Array<Relaton::Bib::Subdivision>] empty without a name
      def subdivision(wg_name, bureau)
        return [] unless wg_name

        [Relaton::Bib::Subdivision.new(
          type: "technical-committee",
          subtype: subtype(wg_name),
          name: [Relaton::Bib::TypedLocalizedString.new(content: wg_name)],
          unit_ref: unit_ref(wg_name, bureau),
        )]
      end

      # @param wg_name [String]
      # @return [String]
      def subtype(wg_name)
        SUBTYPES.each { |pattern, subtype| return subtype if wg_name =~ pattern }
        "work-group"
      end

      # The register reference the workgroup name carries: nil where the name
      # is a focus, working or rapporteur group the register holds no unit for.
      #
      # @param wg_name [String]
      # @param bureau [String, nil] the sector letter
      # @return [Relaton::Org::Unit::UnitRef, nil]
      def unit_ref(wg_name, bureau)
        if (m = STUDY_GROUP.match(wg_name))
          sector = bureau.to_s.casecmp?("R") ? "r" : "t"
          Relaton::Org::Unit::UnitRef.new(
            ref: "#{REGISTER}/itu-#{sector}/sg#{m[1]}",
            scheme: "itu-#{sector}-sg",
            notation: sector == "r" ? "SG #{m[1]}" : "SG#{m[1]}",
          )
        elsif wg_name =~ TSAG
          Relaton::Org::Unit::UnitRef.new(ref: "#{REGISTER}/itu-t/tsag", notation: "TSAG")
        end
      end
    end
  end
end
