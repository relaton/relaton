require "faraday"

module Relaton
  module W3c
    #
    # Faraday middleware that takes a slot from {SafeRealize.pacer} before each
    # HTTP request to api.w3.org.
    #
    # The pacer belongs on the connection, not on `realize`: lutaml-hal serves
    # most realizes from its cache or from a page's `_embedded` payload, with
    # no request. A crawl makes about 170k realizes but only a fraction of
    # them reach the network.
    #
    class PacedRequests < Faraday::Middleware
      # @param env [Faraday::Env]
      # @return [void]
      def on_request(_env)
        SafeRealize.pacer.wait
      end
    end
  end
end
