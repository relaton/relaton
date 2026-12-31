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
