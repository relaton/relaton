# frozen_string_literal: true

module Relaton
  module Store
    # The sync client (relaton#555): keeps a local `Lutaml::Store`
    # Protocol::Store in step with the API's store protocol, in both
    # directions, under the derivation law.
    #
    #   * Within a generation the remote journal tail is applied
    #     digest-conditionally (last-write-wins on changed digests): a remote
    #     put whose digest equals the local digest is a no-op (the conditional
    #     GET answers 304), a differing digest is fetched and stored, and a
    #     remote delete removes the local key unless it is already gone.
    #   * Across a generation mismatch (the local store holds another epoch,
    #     or a generation marker arrives with a new epoch) the corrected
    #     generation is adopted wholesale: the remote key listing replaces the
    #     local key set (locals the listing does not name are ghosts and are
    #     deleted), every differing digest is fetched, and no record is merged
    #     across epochs.
    #   * Local changes are pushed as digest-conditional writes based on the
    #     digest the local change replaced. A 412 (ConflictError) means the
    #     remote moved concurrently; the local write wins (last write wins)
    #     and the push retries once against the current remote digest.
    #
    # The cursors live in `state`, a plain Hash the caller may persist:
    #   "remote_generation" — the remote epoch last synced
    #   "remote_seq"        — the remote journal seq last consumed
    #   "local_seq"         — the local journal seq last pushed
    class Sync
      # @param local [Lutaml::Store::Protocol::Store] the local store (its
      #   journal is the local change log)
      # @param remote [RemoteAdapter] the API's store protocol
      # @param state [Hash] the sync cursors
      def initialize(local:, remote:, state: {})
        @local = local
        @remote = remote
        @state = state
      end

      attr_reader :local, :remote, :state

      # Push local changes, then pull the remote journal.
      def sync
        push
        pull
      end

      # Remote -> local.
      #
      # @return [Hash] the report: full (wholesale adoption), applied, deleted,
      #   skipped
      def pull
        report = { full: false, applied: 0, deleted: 0, skipped: 0 }
        before_seq = @local.journal.last_seq
        remote_state = @remote.state
        generation = remote_state["generation"]

        if @state["remote_generation"] != generation
          return adopt_generation(report, generation, remote_state["head_seq"],
                                  before_seq)
        end

        since = @state["remote_seq"] || 0
        @remote.journal(since: since).each do |entry|
          if entry.generation_marker?
            next if entry.generation == @state["remote_generation"]

            return adopt_generation(report, entry.generation, @remote.head_seq,
                                    before_seq)
          end
          apply(entry, report)
          @state["remote_seq"] = entry.seq
        end
        advance_local_seq(before_seq)
        report
      end

      # Local -> remote.
      #
      # @return [Hash] the report: pushed, conflicts, skipped
      def push
        report = { pushed: 0, conflicts: 0, skipped: 0 }
        since = @state["local_seq"] || 0
        entries = @local.journal_entries(since: since)
        return report if entries.empty?

        baselines = local_baselines(since)
        latest = {}
        entries.each do |entry|
          latest[entry.key] = entry unless entry.generation_marker?
        end
        latest.values.sort_by(&:seq).each do |entry|
          base = baselines[entry.key]
          if entry.put?
            push_put(entry, base, report)
          else
            push_delete(entry, base, report)
          end
        end
        @state["local_seq"] = [@state["local_seq"].to_i, entries.last.seq].max
        report
      end

      private

      # The digest each key held before the pushed journal range: the journal
      # replayed up to `seq`.
      def local_baselines(seq)
        base = {}
        @local.journal_entries.each do |entry|
          break if entry.seq > seq
          next if entry.generation_marker?

          base[entry.key] = entry.put? ? entry.digest : nil
        end
        base
      end

      def apply(entry, report)
        case entry.op
        when "put" then apply_put(entry, report)
        when "delete" then apply_delete(entry, report)
        end
      end

      def apply_put(entry, report)
        local_digest = @local.digest(entry.key)
        if local_digest == entry.digest
          report[:skipped] += 1
          return
        end
        value = @remote.get(entry.key, if_changed: local_digest)
        if value.nil?
          report[:skipped] += 1
        else
          @local.put(entry.key, value)
          report[:applied] += 1
        end
      end

      def apply_delete(entry, report)
        if @local.digest(entry.key).nil? && !@local.exist?(entry.key)
          report[:skipped] += 1
        else
          @local.delete(entry.key)
          report[:deleted] += 1
        end
      end

      # Adopt the corrected generation wholesale: the listing is the truth,
      # differing digests are fetched, ghosts are deleted, and no journal is
      # replayed across the epoch boundary.
      def adopt_generation(report, generation, head_seq, before_seq)
        report[:full] = true
        listing = @remote.key_digests
        seen = {}
        listing.each do |item|
          key = item["key"]
          digest = item["digest"]
          seen[key] = true
          local_digest = @local.digest(key)
          next if digest && local_digest == digest

          value = @remote.get(key, if_changed: local_digest)
          next if value.nil?

          @local.put(key, value)
          report[:applied] += 1
        end
        @local.keys.each do |key|
          next if seen[key]

          @local.delete(key)
          report[:deleted] += 1
        end
        @state["remote_generation"] = generation
        @state["remote_seq"] = head_seq
        advance_local_seq(before_seq)
        report
      end

      # The journal entries a pull wrote are remote mirrors and must not be
      # pushed back: when no local change was pending before the pull, the
      # local cursor moves to the new head.
      def advance_local_seq(before_seq)
        return if @state["local_seq"].to_i < before_seq

        @state["local_seq"] = @local.journal.last_seq
      end

      def push_put(entry, base, report)
        unless @local.exist?(entry.key)
          report[:skipped] += 1
          return
        end
        value = @local.get(entry.key)
        @remote.put_if_unchanged(entry.key, value, base)
        report[:pushed] += 1
      rescue Lutaml::Store::Protocol::ConflictError
        report[:conflicts] += 1
        retry_put(entry.key, value, report)
      end

      def retry_put(key, value, report)
        current = @remote.digest(key)
        @remote.put_if_unchanged(key, value, current)
        report[:pushed] += 1
      rescue Lutaml::Store::Protocol::ConflictError
        report[:skipped] += 1
      end

      def push_delete(entry, base, report)
        if @remote.delete(entry.key, if_match: base)
          report[:pushed] += 1
        else
          report[:skipped] += 1
        end
      rescue Lutaml::Store::Protocol::ConflictError
        report[:conflicts] += 1
      end
    end
  end
end
