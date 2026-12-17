require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Niso is the National Information Standards Organization flavor.
#
# NISO deposits every publication with a DOI under Crossref prefix `10.3789`
# (type `standard`): the NISO RP and TR series and the joint ANSI/NISO Z39
# designations. `DataFetcher` crawls them into the `relaton-data-niso` data
# repo with a pubid `index-v2`, and `Bibliography` reads that index. The
# ANSI/NISO records are keyed by `Pubid::Ansi` (their printed designation is
# an ANSI identifier) and are reached through ANSI's co-publisher fall-through
# to this flavor. See docs/niso.md.
module Relaton
  module Niso
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-niso/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-niso/main/".freeze

    autoload :Util,         "relaton/niso/util"
    autoload :Designation,  "relaton/niso/designation"
    autoload :ItemData,     "relaton/niso/item_data"
    autoload :Item,         "relaton/niso/item"
    autoload :Bibitem,      "relaton/niso/bibitem"
    autoload :Bibdata,      "relaton/niso/bibdata"
    autoload :DataFetcher,  "relaton/niso/data_fetcher"
    autoload :Bibliography, "relaton/niso/bibliography"
    autoload :Processor,    "relaton/niso/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
