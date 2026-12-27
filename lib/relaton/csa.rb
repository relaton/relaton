require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Csa is the CSA Group (Canadian Standards Association) flavor.
#
# CSA Group publishes no catalogue a crawler can read: `www.csagroup.org`
# redirects to `store.csastandards.org`, and the store answers every request
# with `403` and a Cloudflare JS bot challenge (probed 2026-12-27), which was
# not bypassed. CSA Group has no Crossref member prefix carrying standards, so
# there is no Crossref fallback either. See docs/csa.md.
#
# The flavor therefore carries the client half — routing on the `CSA` and
# `CAN/CSA` prefixes, `Pubid::Csa` as its identifier, the document series a
# designation names, and the index reader — and the records arrive from a
# source that can read them.
module Relaton
  module Csa
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-csa/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-csa/main/".freeze

    autoload :Util,         "relaton/csa/util"
    autoload :Designation,  "relaton/csa/designation"
    autoload :ItemData,     "relaton/csa/item_data"
    autoload :Item,         "relaton/csa/item"
    autoload :Bibitem,      "relaton/csa/bibitem"
    autoload :Bibdata,      "relaton/csa/bibdata"
    autoload :Bibliography, "relaton/csa/bibliography"
    autoload :Processor,    "relaton/csa/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
