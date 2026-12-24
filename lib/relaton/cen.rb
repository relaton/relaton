# frozen_string_literal: true

require "digest/md5"
require_relative "core/http_agent"
require_relative "core"
require "isoics"
require "pubid"
require_relative "bib"
require_relative "version"
require_relative "cen/util"
require_relative "cen/model/item"
require_relative "cen/model/bibitem"
require_relative "cen/model/bibdata"
require_relative "cen/scraper"
require_relative "cen/hit_collection"
require_relative "cen/hit"
require_relative "cen/bibliography"

module Relaton
  module Cen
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
