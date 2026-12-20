# frozen_string_literal: true

require_relative "core/request_error"

# The usage-library store layer (relaton/relaton#555): the store protocol
# (lutaml/lutaml-store#35) against api.relaton.org (relaton-api-js#160) —
# a remote adapter speaking the protocol's HTTP mapping, and the sync
# client that keeps a local store in step with it.
module Relaton
  module Store
    # A store-protocol answer the adapter could not use (a non-2xx the
    # operation does not treat as a protocol result).
    class Error < Relaton::Error
      # @return [Integer, nil] the HTTP status of the answer
      attr_reader :status

      def initialize(message, status: nil)
        super(message)
        @status = status
      end
    end

    autoload :RemoteAdapter, "relaton/store/remote_adapter"
    autoload :Sync, "relaton/store/sync"
  end
end
