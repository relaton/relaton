require_relative "iso"
require_relative "version"
require_relative "shareable"
require_relative "bsi/util"
require_relative "bsi/item_data"
require_relative "bsi/model/item"
require_relative "bsi/model/relation"
require_relative "bsi/model/bibitem"
require_relative "bsi/model/bibdata"
require_relative "bsi/scraper"
require_relative "bsi/hit_collection"
require_relative "bsi/hit"
require_relative "bsi/bibliography"

module Relaton
  module Bsi
    # The machine-index flavour the Pages site serves (the relaton#206
    # contract): `Relaton::Cli::IndexSiteGenerator#index_name_for` resolves
    # it when a data repository publishes its index site.
    INDEXFILE = "index-v2".freeze

    # Catalogue products BSI sells that are not standard designations: product
    # names, kits and guides with no designation grammar can read (owner-
    # approved special-case policy, pubid-grammar#226 / relaton-data-bsi#2).
    # The Pages machine index excludes them without reporting them as
    # unparseable; the browsable site still lists them, and `index-v1` keeps
    # each by its printed string. Curated exact printed ids.
    INDEX_EXCEPTIONS = Relaton::Shareable.deep_freeze([
      "ASME COMPSET+34 ASME BINDERS:2025",
      "ASME CompSet+33 US ASME Binders:2019",
      "ASME Complete Set:2019",
      "BSI Conversion Slide",
      "BSI ROOT Thesaurus",
      "BSI Shade gauge",
      "BuyIT Guidelines",
      "Conversion Chart for Height and Weight",
      "Cyber Essentials",
      "Electronic BK- ISM v1.0 BS 7799",
      "Electronic Book- QMS v2.0",
      "Electronic Manager for QS9000",
      "Fire Tests",
      "ICO Guide to Data Protection",
      "Innovation Guide",
      "Innovation Solution Pack",
      "Innovation Solution Pack: Written Guide",
      "ISO Integrated management systems:2026",
      "PCI DSS Quick Reference Guide",
      "Quality Management for SMEs",
      "RA Software Tool",
      "Readimetric Converter",
      "Silos",
      "Standards for schools and colleges",
    ])

    # The curated non-designation docids the machine index leaves out without
    # reporting them (see {INDEX_EXCEPTIONS}).
    # @return [Array<String>]
    def self.index_exceptions
      INDEX_EXCEPTIONS
    end

    # The reseller publishers whose grammars read a BSI catalogue row's
    # designation (relaton-data-bsi#2 / #4), in the order they are consulted
    # — the same list the crawler's BSI adapter uses. A row whose designator
    # is another publisher's standard (`ASME A17.5:2011/CSA B44.1-11`,
    # `ASTM D4217 - 07(2017)`) is keyed by that publisher's identifier; the
    # Pages machine index routes a docid the BSI grammar rejects through
    # these before falling back to the committed index.
    INDEX_FOREIGN_FLAVORS = Relaton::Shareable.deep_freeze(%i[
      Astm Sae Asme Csa Api Aami Ul Iso Iec CenCenelec Ansi
    ])

    # The foreign publisher's identifier for a BSI catalogue designation,
    # or nil when no reseller grammar reads it. A flavour whose declared
    # prefix claims the string is tried before the declared order, as in
    # the crawler adapter.
    # @param printed [String]
    # @return [Pubid::Identifier, nil]
    def self.index_route(printed)
      text = printed.to_s
      claimed = INDEX_FOREIGN_FLAVORS.select { |flavor| index_prefix_claims?(flavor, text) }
      (claimed + (INDEX_FOREIGN_FLAVORS - claimed)).each do |flavor|
        identifier = index_parse(flavor, text)
        return identifier if identifier
      end
      nil
    end

    # @param flavor [Symbol]
    # @param text [String]
    # @return [Boolean]
    def self.index_prefix_claims?(flavor, text)
      ::Pubid.prefixes(flavor).any? { |prefix| ::Pubid.prefix_match?(text, prefix) }
    rescue ArgumentError
      false
    end

    # @param flavor [Symbol]
    # @param text [String]
    # @return [Pubid::Identifier, nil]
    def self.index_parse(flavor, text)
      ::Pubid.const_get(flavor)::Identifier.parse(text)
    rescue StandardError
      nil
    end

    # Returns hash of XML greammar
    # @return [String]
    def self.grammar_hash
      # gem_path = File.expand_path "..", __dir__
      # grammars_path = File.join gem_path, "grammars", "*"
      # grammars = Dir[grammars_path].sort.map { |gp| File.read gp }.join
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
