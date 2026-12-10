require_relative "iso"
require_relative "version"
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
