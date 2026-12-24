# frozen_string_literal: true

require "digest/md5"
require_relative "core/http_agent"
require_relative "core"
require "isoics"
require "pubid"
require_relative "bib"
require_relative "version"
require_relative "evs/util"
require_relative "evs/model/item"
require_relative "evs/model/bibitem"
require_relative "evs/model/bibdata"
require_relative "evs/scraper"
require_relative "evs/hit_collection"
require_relative "evs/hit"
require_relative "evs/bibliography"

module Relaton
  module Evs
    # The machine-index flavour the Pages site serves (the relaton#206
    # contract): `Relaton::Cli::IndexSiteGenerator#index_name_for` resolves
    # it when a data repository publishes its index site.
    INDEXFILE = "index-v2".freeze

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
