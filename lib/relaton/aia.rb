require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Aia is the AIA (Aerospace Industries Association of America) flavor,
# the publisher of the National Aerospace Standards.
#
# AIA publishes its catalogue as **NAS/NASM mailings**: one PDF memorandum a
# month at `https://www.aia-aerospace.org/standards/`, addressed to the National
# Aerospace Standards Committee, listing every standard the mailing carries —
# its designation, revision, status code, project/custodian and title in a fixed
# column layout. Fourteen public mailings at the 2026-12-27 count, holding 198
# standards between them. There is no catalogue search, no JSON endpoint and no
# Crossref source: the mailings are the dataset. See docs/aia.md.
#
# `relaton-fetch`'s `aia` adapter reads those PDFs into `relaton-data-aia` with
# a pubid `index-v2`, and {Relaton::Aia::Bibliography} reads that index.
module Relaton
  module Aia
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-aia/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-aia/main/".freeze

    autoload :Util,         "relaton/aia/util"
    autoload :Designation,  "relaton/aia/designation"
    autoload :Parser,       "relaton/aia/parser"
    autoload :ItemData,     "relaton/aia/item_data"
    autoload :Item,         "relaton/aia/item"
    autoload :Bibitem,      "relaton/aia/bibitem"
    autoload :Bibdata,      "relaton/aia/bibdata"
    autoload :Bibliography, "relaton/aia/bibliography"
    autoload :Processor,    "relaton/aia/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
