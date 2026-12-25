require "pubid"
require_relative "index"
require_relative "bib"
require_relative "version"
require_relative "nist/util"
require_relative "nist/item_data"
require_relative "nist/item"
require_relative "nist/relation"
require_relative "nist/bibitem"
require_relative "nist/bibdata"
require_relative "nist/pubs_export"
require_relative "nist/hit"
require_relative "nist/hit_collection"
require_relative "nist/scraper"
require_relative "nist/cswp"
require_relative "nist/bibliography"
# require_relative "nist/tech_pubs_parser"

module Relaton
  module Nist
    # Pubid-based index (index-v2): `:id` is a Pubid::Nist::Identifier hash, so
    # search narrows by number via binary search. The legacy string index-v1
    # (for older gem versions) is rebuilt separately by the relaton-data-nist
    # crawler, not by this gem's DataFetcher.
    INDEXFILE = "index-v2".freeze
    PAGES_URL = "https://relaton.github.io/relaton-data-nist/".freeze

    class Error < StandardError; end

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
