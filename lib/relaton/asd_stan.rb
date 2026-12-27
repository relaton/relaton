require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::AsdStan is the ASD-STAN (ASD Standards Initiative of the Aerospace,
# Security and Defence Industries Association of Europe) flavor.
#
# ASD-STAN publishes its catalogue as five listing pages on
# `www.asd-europe.org/standards-specifications/`, each naming the documents of
# one programme: the Safety Management System standard (`SM-0001`, its issues
# and its supplement), the S-Series of Integrated Product Support
# specifications (`S1000D`, `S2000M`, …, each on its own `s-series.org` site),
# the S-Series software evaluation checklists, and Simplified Technical English
# (`ASD-STE100`). Fourteen documents at the 2026-12-27 count. See
# docs/asd-stan.md.
#
# `relaton-fetch`'s `asd_stan` adapter walks those pages into
# `relaton-data-asd-stan` with a pubid `index-v2`, and
# {Relaton::AsdStan::Bibliography} reads that index.
module Relaton
  module AsdStan
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-asd-stan/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-asd-stan/main/".freeze

    autoload :Util,         "relaton/asd_stan/util"
    autoload :Designation,  "relaton/asd_stan/designation"
    autoload :Parser,       "relaton/asd_stan/parser"
    autoload :ItemData,     "relaton/asd_stan/item_data"
    autoload :Item,         "relaton/asd_stan/item"
    autoload :Bibitem,      "relaton/asd_stan/bibitem"
    autoload :Bibdata,      "relaton/asd_stan/bibdata"
    autoload :Bibliography, "relaton/asd_stan/bibliography"
    autoload :Processor,    "relaton/asd_stan/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
