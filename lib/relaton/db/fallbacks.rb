# frozen_string_literal: true

module Relaton
  class Db
    # Per-flavor count of the fetches whose answer came from the flavor's own
    # `get` because the API tier did not answer (relaton/relaton#873). The
    # fallback is a *miss* when the API was asked and gave no usable answer
    # (a 404, a failed or unreadable request, another document, a provisional
    # negative), and a *decline* when the API was not asked at all (`use_api`
    # off, an all-parts query, a query with no key, a publication date range
    # the flavor filters by).
    #
    # The counts live in this Ractor's Relaton::Context — one store per
    # Ractor, shared by its threads — keyed by the flavor's short name
    # (`Core::Processor#short`, e.g. `:relaton_iso`):
    #
    #   Relaton::Db.fallback_counts
    #   # => { relaton_iso: { misses: 2, declines: 5 } }
    #
    # A flavor appears once a fallback of either kind is counted.
    module Fallbacks
      KEY = :relaton_db_fallback_counts

      class << self
        # Count one fallback.
        #
        # @param short [Symbol] the flavor's short name (`processor.short`)
        # @param kind [Symbol] `:miss` or `:decline`
        def record(short, kind)
          store = current_store
          store[:mutex].synchronize do
            counts = store[:counts][short] ||= { misses: 0, declines: 0 }
            counts[kind == :decline ? :declines : :misses] += 1
          end
        end

        # The counts so far, as a copy.
        #
        # @return [Hash{Symbol => Hash{Symbol => Integer}}]
        def counts
          store = current_store
          store[:mutex].synchronize do
            store[:counts].transform_values(&:dup)
          end
        end

        # Drop this Ractor's counts (the spec seam).
        def reset!
          Relaton::Context.current.reset(KEY)
        end

        private

        # @return [Hash] this Ractor's `{ mutex:, counts: }` store
        def current_store
          Relaton::Context.current.fetch(KEY) do
            { mutex: Mutex.new, counts: {} }
          end
        end
      end
    end
  end
end
