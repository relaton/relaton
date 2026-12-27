require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Ashrae is the ASHRAE (American Society of Heating, Refrigerating and
# Air-Conditioning Engineers) flavor.
#
# ASHRAE publishes no catalogue a crawler can read: `www.ashrae.org` and
# `standards.ashrae.org` answer every request — the standards index, the
# sitemap, a document page — with `403` and a Cloudflare JS bot challenge (all
# probed 2026-12-27), and the challenge was not bypassed. Its Crossref prefix
# `10.63044` holds journal and conference papers and **no** work of type
# `standard`, so there is no Crossref fallback either. See docs/ashrae.md.
#
# The flavor therefore carries the client half — routing on the `ASHRAE` and
# `ANSI/ASHRAE` prefixes, `Pubid::Ashrae` as its identifier, the document
# series a designation names, and the index reader — and the records arrive
# from a source that can read them.
module Relaton
  module Ashrae
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-ashrae/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-ashrae/main/".freeze

    autoload :Util,         "relaton/ashrae/util"
    autoload :Designation,  "relaton/ashrae/designation"
    autoload :ItemData,     "relaton/ashrae/item_data"
    autoload :Item,         "relaton/ashrae/item"
    autoload :Bibitem,      "relaton/ashrae/bibitem"
    autoload :Bibdata,      "relaton/ashrae/bibdata"
    autoload :Bibliography, "relaton/ashrae/bibliography"
    autoload :Processor,    "relaton/ashrae/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
