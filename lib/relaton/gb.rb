require "digest/md5"
require_relative "core/http_agent"
require_relative "core"
require_relative "iso"
require "cnccs"
require_relative "version"
require_relative "gb/util"
require_relative "gb/item_data"
require_relative "gb/item"
require_relative "gb/bibitem"
require_relative "gb/bibdata"
require_relative "gb/bibliography"

# if defined? Relaton
#   require "relaton_gb/processor"
#   # don't register the gem if it's required form relaton's registry
#   return if caller.detect { |c| c.include? "register_gems" }

#   Relaton::Registry.instance.register RelatonGb::Processor
# end

module Relaton
  module Gb
    # The machine-index flavour the Pages site serves (the relaton#206
    # contract): `Relaton::Cli::IndexSiteGenerator#index_name_for` resolves
    # it when a data repository publishes its index site.
    INDEXFILE = "index-v2".freeze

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
