# frozen_string_literal: true

require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Nema is the National Electrical Manufacturers Association flavor.
#
# NEMA publishes and sells its standards through the NEMA Standards Store
# (https://www.makeitelectric.store/us): the NEMA series (MG, MW, ICS, ...)
# and the joint ANSI/NEMA and ANSI/ASHRAE/NEMA designations. `DataFetcher`
# reads the store's commerce API into the `relaton-data-nema` data repo with
# a pubid `index-v2`, and `Bibliography` reads that index. See docs/nema.md.
module Relaton
  module Nema
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site.
    PAGES_URL = "https://relaton.github.io/relaton-data-nema/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-nema/main/".freeze

    autoload :Util,         "relaton/nema/util"
    autoload :Designation,  "relaton/nema/designation"
    autoload :ItemData,     "relaton/nema/item_data"
    autoload :Item,         "relaton/nema/item"
    autoload :Bibitem,      "relaton/nema/bibitem"
    autoload :Bibdata,      "relaton/nema/bibdata"
    autoload :DataFetcher,  "relaton/nema/data_fetcher"
    autoload :Bibliography, "relaton/nema/bibliography"
    autoload :Processor,    "relaton/nema/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
