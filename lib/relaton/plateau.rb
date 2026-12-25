require "net/http"
require "uri"
require "pubid"
require_relative "index"
require_relative "iso"
require_relative "version"
require_relative "plateau/util"
# require_relative "plateau/docidentifier"
# require_relative "plateau/document_type"
require_relative "plateau/item"
require_relative "plateau/bibitem"
require_relative "plateau/bibdata"
require_relative "plateau/hit_collection"
require_relative "plateau/bibliography"
require_relative "plateau/processor"
# require_relative "plateau/xml_parser"
# require_relative "plateau/hash_converter"

module Relaton
  module Plateau
    INDEXFILE = "index-v2".freeze
    PAGES_URL = "https://relaton.github.io/relaton-data-plateau/".freeze

    class Error < StandardError; end

    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
