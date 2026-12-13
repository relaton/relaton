require "digest/md5"
require "pubid"
require_relative "version"
require_relative "ansi/bibliography"

module Relaton
  # ANSI designations (relaton#45). A routing-only flavor: ANSI publishes
  # no machine-readable catalogue, so the flavor holds no records and no
  # index. It owns the `ANSI` prefix, and a fetch falls through to the
  # co-publishers' flavors.
  module Ansi
    module_function

    # @return [String]
    def grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
