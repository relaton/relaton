# Not lazy: DataFetcher names ::Pubid::Calconnect::Identifier as the index
# `pubid_class:`, and Docidentifier parses every docid through it.
# (The ECMA/IANA/IHO/OGC form; spec/relaton/lazy_loading_spec.rb guards that
# this file is not itself loaded when a Db is built.)
require "pubid"
require_relative "index"
require_relative "core"
require_relative "version"
require_relative "calconnect/model/item"
require_relative "calconnect/util"
require_relative "calconnect/model/bibitem"
require_relative "calconnect/model/bibdata"
require_relative "calconnect/bibliography"
require_relative "calconnect/hit_collection"
require_relative "calconnect/hit"
require_relative "calconnect/scraper"

module Relaton
  module Calconnect
    class Error < StandardError; end

    # The one index this flavor builds and reads: pubid-keyed rows
    # (`_type: pubid:calconnect:standard`), via
    # `pubid_class: ::Pubid::Calconnect::Identifier`.
    # `relaton-data-calconnect`'s crawler derives the legacy `index-v1` from
    # these rows for released consumers, so it is not produced or read here.
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206) —
    # manifest + per-shard rows read by HitCollection's index; the zip stays
    # on the Pages site for the whole-index retry on a miss.
    PAGES_URL = "https://relaton.github.io/relaton-data-calconnect/".freeze

    # Returns hash of XML reammar
    # @return [String]
    def self.grammar_hash
      # gem_path = File.expand_path "..", __dir__
      # grammars_path = File.join gem_path, "grammars", "*"
      # grammars = Dir[grammars_path].sort.map { |gp| File.read gp }.join
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
