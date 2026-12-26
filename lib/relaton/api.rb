require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Api is the API (American Petroleum Institute) flavor.
#
# The name is the publisher's own token and matches `Pubid::Api`, as every other
# flavor in this gem matches its pubid grammar. It is **not** the
# api.relaton.org client: that is {Relaton::ApiClient} (and `Db::ApiResolver`,
# the tier that consults it), which share the word and nothing else.
#
# API publishes no readable catalogue. Its webstore's product data comes from an
# Azure APIM endpoint that answers `401 Access denied due to missing
# subscription key`, its product pages are a React application that renders no
# product data server-side, and its sitemap names 261 `/standards/<code>` URLs by
# a numeric store code rather than by a public designation — so a crawl cannot
# read a designation, a title or a date. See docs/api.md.
#
# The flavor therefore carries the client half — routing on the `API` prefix,
# `Pubid::Api` as its identifier, the document series a designation names, and
# the index reader — and the records arrive from a source that can read them.
module Relaton
  module Api
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-api/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-api/v2/".freeze

    autoload :Util,         "relaton/api/util"
    autoload :Designation,  "relaton/api/designation"
    autoload :ItemData,     "relaton/api/item_data"
    autoload :Item,         "relaton/api/item"
    autoload :Bibitem,      "relaton/api/bibitem"
    autoload :Bibdata,      "relaton/api/bibdata"
    autoload :Bibliography, "relaton/api/bibliography"
    autoload :Processor,    "relaton/api/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
