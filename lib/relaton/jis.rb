# frozen_string_literal: true

require "net/http"
require_relative "core/http_agent"
require "pubid"
require_relative "iso"
require_relative "index"
require_relative "version"
require_relative "jis/util"
require_relative "jis/item"
require_relative "jis/bibitem"
require_relative "jis/bibdata"
require_relative "jis/hit_collection"
require_relative "jis/bibliography"

module Relaton
  module Jis
    # The pubid index. relaton-data-jis rebuilds the legacy index-v1 from data/.
    INDEXFILE = "index-v2"
    PAGES_URL = "https://relaton.github.io/relaton-data-jis/"

    class Error < StandardError; end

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
