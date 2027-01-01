# frozen_string_literal: true

module Relaton
  class Db
    # Bulk fetch (relaton/relaton#1008): resolve many references in one call,
    # answering valid cache hits first and sending the API-eligible misses to
    # `POST /v3/documents/batch` in chunks of 100. Every batch answer keeps
    # the identity check of a single API answer: an answer whose key is not
    # the query's is discarded, and a miss, unreadable or mismatched answer
    # falls back to the flavor's `get` without another API round trip. Batch
    # answers carry no ETag, so a row stored from one is written without an
    # ETag; a later single fetch of the stale row revalidates it with a GET.
    #
    # Queries the API tier declines today stay on the per-reference path:
    # an all-parts query, a publication date range, `use_api` off, offline
    # mode, a `fetch_db` call, a compound reference (`A + B`, `A, B`) and a
    # URN the flavor rewrites (relaton-api-js#406 adds per-query options to
    # the batch endpoint for the first two).
    #
    # @param refs [Array<String>] the references
    # @param year [String, Integer, nil] the year for every reference
    # @param opts [Hash] the fetch options (Db#fetch)
    # @return [Array<Relaton::Bib::ItemData, nil>] one answer per reference,
    #   in the order given
    def fetch_many(refs, year: nil, opts: {})
      references = Array(refs).map { |ref| ref.to_s.strip }
      return [] if references.empty?

      plans = references.map { |ref| batch_plan ref, year, opts }
      results = Array.new(references.size)
      api = []
      fallback = []

      plans.each_with_index do |plan, index|
        case plan[:kind]
        when :cached then results[index] = plan[:item]
        when :not_found then results[index] = nil
        when :api then api << [index, plan]
        else fallback << [index, plan]
        end
      end

      api.each_slice(ApiResolver::BATCH_MAX) do |chunk|
        answers = ApiResolver.batch(chunk.map { |_, plan| plan[:api_query] })
        chunk.each_with_index do |(index, plan), offset|
          item = answers && batch_item(plan, answers[offset])
          if item
            store_batch_item plan, item, year
            results[index] = item
          else
            fallback << [index, plan]
          end
        end
      end

      fallback.sort_by!(&:first)
      fallback.each do |index, plan|
        results[index] = fetch_fallback(references[index], year, opts, plan)
      end
      results
    end

    private

    # The fallback fetch for one reference: a query the batch API answered
    # (a miss, mismatch or failed request) asks the flavor without another
    # API GET, through `API_SETTLED`; every other query takes the existing
    # per-reference path unchanged.
    def fetch_fallback(reference, year, opts, plan)
      return fetch(reference, year, opts) unless plan[:kind] == :api

      fetch reference, year, opts.merge(API_SETTLED => true)
    end

    def batch_eligible?(opts)
      Db.configuration.use_api && !Db.configuration.offline &&
        !opts[:all_parts] && !opts[:fetch_db] && !date_range?(opts)
    end

    # One reference's plan: a valid cache answer, an API batch query, or the
    # existing per-reference path (anything with no API batch equivalent).
    def batch_plan(reference, year, opts)
      return { kind: :single } unless batch_eligible? opts

      stdclass, pubid = @registry.route(reference)
      processor = @registry[stdclass]
      return { kind: :single } if processor.urn_to_code(reference)
      return { kind: :single } if compound_reference?(reference)

      _, searchcode = strip_id_wrapper(reference, stdclass)
      remote = processor.remote_key searchcode
      _query, id = query_and_key(searchcode, year, opts, stdclass, pubid)
      key = remote ? nil : id
      return { kind: :single } unless remote || key.is_a?(::Pubid::Identifier)
      return { kind: :single } if !remote && !processor.api_identity_possible?(key)

      if id && !opts[:no_cache]
        verdict = cached_verdict(id, year, stdclass)
        return verdict if verdict
      end

      asked = remote || key
      { kind: :api, stdclass: stdclass, processor: processor,
        id: id, key: key, remote: remote,
        api_query: processor.remote_key(asked.to_s) || asked.to_s }
    rescue StandardError
      # Whatever makes the plan fail is the existing path's to raise (or
      # answer): an unknown reference, a reference the pubid refuses.
      { kind: :single }
    end

    # A valid cached answer for the query key: the cached document (a
    # `:cached` plan with its item), or a still-valid cached not-found (a
    # `:not_found` plan that needs no request). Mirrors the cache decision of
    # `Db#check_bibliocache`/`new_bib_entry`: only a valid entry answers, a
    # stale one is a miss, and the local cache wins over the global one.
    def cached_verdict(id, year, stdclass)
      [@local_db, @db].compact.each do |cache|
        next unless cache.valid_entry?(id, year)

        entry = cache.read(id)
        next unless entry

        if entry.is_a?(String)
          return { kind: :cached, item: bib_retval(entry, stdclass) }
        end

        return { kind: :not_found }
      end
      nil
    end

    def compound_reference?(reference)
      reference.split(" + ").size > 1 || reference.split(", ").size > 1
    end

    # The document a batch result answers for the query, after the same
    # checks a single API answer passes (`ApiResolver.read` and
    # `Db#api_identity?`), or nil when the flavor must answer instead.
    def batch_item(plan, answer)
      return unless answer.is_a?(Hash) && answer["status"] == "found"

      content = answer["content"]
      return unless content.is_a?(String)

      bib = read_batch_answer plan, content
      bib && accept_batch_identity(plan, bib)
    rescue StandardError => e
      Util.info "api.relaton.org: unreadable batch answer (#{e.class}); " \
                "asking the flavor", key: plan[:api_query]
      nil
    end

    def read_batch_answer(plan, content)
      bib = plan[:processor].from_yaml content
      return bib if bib.is_a?(Relaton::Bib::ItemData)

      Util.info "api.relaton.org: batch answer is not a document " \
                "(#{bib.class}); asking the flavor", key: plan[:api_query]
      nil
    end

    def accept_batch_identity(plan, bib)
      return bib if api_identity?(bib, plan[:key], plan[:processor],
                                  plan[:remote])

      Util.info "api.relaton.org: batch answered another document " \
                "(#{bib.docidentifier.first&.content}); asking the flavor",
                key: plan[:api_query]
      nil
    end

    # Store an accepted batch answer as `fetch_entry` stores a single API
    # answer, without an ETag (the batch response carries none): a stale row
    # is expired first, so a dated query's subset row does not outlive it.
    def store_batch_item(plan, bib, year)
      id = plan[:id]
      db = id && (@local_db || @db)
      return unless db

      entry = bib_entry bib
      @semaphore.synchronize do
        db.expire id, year
        save_bib db, id, bib, entry, plan[:stdclass]
      end
    end
  end
end
