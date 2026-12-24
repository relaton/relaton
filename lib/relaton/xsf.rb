# frozen_string_literal: true

require_relative "core/http_agent"
# pubid loads with the flavor, for the ::Pubid::Xsf::Identifier that the
# index code names. Processor#remove_index_file names no pubid class: the
# delete never reads the index (see docs/index.md).
require "pubid"
require_relative "index"
require_relative "bib"
require_relative "version"
require_relative "xsf/util"
require_relative "xsf/item_data"
require_relative "xsf/item"
require_relative "xsf/bibitem"
require_relative "xsf/bibdata"
require_relative "xsf/hit"
require_relative "xsf/hit_collection"
require_relative "xsf/bibliography"

module Relaton
  module Xsf
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206) —
    # manifest + per-shard rows read by the consumer's index; the zip stays
    # on the Pages site for the whole-index retry on a miss.
    PAGES_URL = "https://relaton.github.io/relaton-data-xsf/"

    class Error < StandardError; end

    # Your code goes here...
    def self.grammar_hash
      # gem_path = File.expand_path "..", __dir__
      # grammars_path = File.join gem_path, "grammars", "*"
      # grammars = Dir[grammars_path].sort.map { |gp| File.read gp }.join
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
