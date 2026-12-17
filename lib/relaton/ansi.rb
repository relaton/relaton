require "digest/md5"
require "pubid"
require_relative "version"
require_relative "ansi/bibliography"

module Relaton
  autoload :Bib, "relaton/bib" unless autoload?(:Bib) || const_defined?(:Bib)

  # ANSI designations (relaton#45). ANSI publishes no machine-readable
  # catalogue, so the flavor holds no index: it serves a small curated set
  # of records (`data/ansi/`) and otherwise falls through to the
  # co-publishers' flavors.
  module Ansi
    module_function

    # @return [String]
    def grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
