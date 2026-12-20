# frozen_string_literal: true

require "lutaml/store"

# An in-process endpoint satisfying the same operations as the API's store
# protocol adapter, backed by a real Protocol::Store — the remote side of
# the sync specs without an HTTP transport.
module StoreSyncSpec
  class Remote
    def initialize(store)
      @store = store
    end

    def state
      { "generation" => @store.generation, "head_seq" => @store.journal.last_seq }
    end

    def head_seq
      @store.journal.last_seq
    end

    def journal(since: 0)
      @store.journal_entries(since: since)
    end

    def key_digests
      @store.keys.map { |key| { "key" => key, "digest" => @store.digest(key) } }
    end

    def get(key, if_changed: nil)
      @store.get(key, if_changed: if_changed)
    end

    def digest(key)
      @store.digest(key)
    end

    def put_if_unchanged(key, value, digest)
      @store.put_if_unchanged(key, value, digest)
    end

    def delete(key, if_match: nil)
      unless if_match.nil? || @store.digest(key) == if_match
        raise Lutaml::Store::Protocol::ConflictError, "digest conflict for #{key.inspect}"
      end

      return false unless @store.exist?(key)

      @store.delete(key)
      true
    end
  end
end

# The sync client (relaton#555): journal tailing in both directions under the
# derivation law — digest-conditional last-write-wins within a generation,
# wholesale adoption across a generation mismatch.
RSpec.describe Relaton::Store::Sync do
  let(:local) { Lutaml::Store::Protocol::Store.new(adapter: Lutaml::Store::Adapter.resolve(:memory)) }
  let(:remote_store) { Lutaml::Store::Protocol::Store.new(adapter: Lutaml::Store::Adapter.resolve(:memory)) }
  let(:remote) { StoreSyncSpec::Remote.new(remote_store) }
  let(:state) { {} }
  let(:sync) { described_class.new(local: local, remote: remote, state: state) }

  describe "#pull" do
    it "adopts the first generation wholesale: every listed key lands locally" do
      remote_store.put("A", { "t" => 1 })
      remote_store.put("B", { "t" => 2 })

      report = sync.pull

      expect(report[:full]).to be(true)
      expect(report[:applied]).to eq(2)
      expect(local.get("A")).to eq({ "t" => 1 })
      expect(local.get("B")).to eq({ "t" => 2 })
      expect(state["remote_generation"]).to eq(1)
      expect(state["remote_seq"]).to eq(remote.head_seq)
      expect(state["local_seq"]).to eq(local.journal.last_seq)
    end

    it "is a no-op when nothing moved since the last pull" do
      remote_store.put("A", { "t" => 1 })
      sync.pull

      report = sync.pull

      expect(report[:full]).to be(false)
      expect(report[:applied]).to eq(0)
    end

    it "applies journal puts and deletes incrementally within the generation" do
      remote_store.put("A", { "t" => 1 })
      remote_store.put("B", { "t" => 2 })
      sync.pull

      remote_store.put("A", { "t" => 10 })
      remote_store.delete("B")
      report = sync.pull

      expect(report[:full]).to be(false)
      expect(report[:applied]).to eq(1)
      expect(report[:deleted]).to eq(1)
      expect(local.get("A")).to eq({ "t" => 10 })
      expect(local.exist?("B")).to be(false)
    end

    it "skips a remote put whose digest is the digest the local store holds" do
      remote_store.put("A", { "t" => 1 })
      sync.pull

      remote_store.put("A", { "t" => 1 })
      report = sync.pull

      expect(report[:applied]).to eq(0)
      expect(report[:skipped]).to eq(1)
      expect(local.get("A")).to eq({ "t" => 1 })
    end

    it "adopts a new generation wholesale and reconciles ghosts" do
      remote_store.put("A", { "t" => 1 })
      remote_store.put("B", { "t" => 2 })
      sync.pull

      remote_store.delete("B")
      remote_store.bump_generation!
      remote_store.put("C", { "t" => 3 })
      report = sync.pull

      expect(report[:full]).to be(true)
      expect(state["remote_generation"]).to eq(2)
      expect(local.exist?("B")).to be(false)
      expect(local.get("C")).to eq({ "t" => 3 })
      expect(local.get("A")).to eq({ "t" => 1 })
    end

    it "deletes local keys the remote does not hold on a wholesale adoption" do
      remote_store.put("A", { "t" => 1 })
      sync.pull
      local.put("LOCAL-ONLY", { "t" => 9 })
      remote_store.bump_generation!

      report = sync.pull

      expect(report[:full]).to be(true)
      expect(report[:deleted]).to eq(1)
      expect(local.exist?("LOCAL-ONLY")).to be(false)
    end
  end

  describe "#push" do
    before do
      remote_store.put("A", { "t" => 1 })
      remote_store.put("B", { "t" => 2 })
      sync.pull
    end

    it "publishes local puts with the base digest the local change replaced" do
      local.put("A", { "t" => 10 })
      report = sync.push

      expect(report[:pushed]).to eq(1)
      expect(remote_store.get("A")).to eq({ "t" => 10 })
      expect(state["local_seq"]).to eq(local.journal.last_seq)

      again = sync.push
      expect(again[:pushed]).to eq(0)
    end

    it "publishes a new local key" do
      local.put("C", { "t" => 3 })
      report = sync.push

      expect(report[:pushed]).to eq(1)
      expect(remote_store.get("C")).to eq({ "t" => 3 })
    end

    it "publishes local deletes" do
      local.delete("B")
      report = sync.push

      expect(report[:pushed]).to eq(1)
      expect(remote_store.exist?("B")).to be(false)
    end

    it "lets the local write win a digest conflict (last write wins)" do
      remote_store.put("A", { "t" => 20 }) # remote moved concurrently
      local.put("A", { "t" => 30 })

      report = sync.push

      expect(report[:conflicts]).to eq(1)
      expect(report[:pushed]).to eq(1)
      expect(remote_store.get("A")).to eq({ "t" => 30 })
    end

    it "does not echo remote-applied entries back to the remote" do
      remote_store.put("A", { "t" => 11 })
      sync.pull

      report = sync.push

      expect(report[:pushed]).to eq(0)
      expect(report[:conflicts]).to eq(0)
    end
  end

  describe "#sync" do
    it "pushes then pulls: local changes land remotely and remote changes locally" do
      remote_store.put("A", { "t" => 1 })
      sync.sync

      local.put("A", { "t" => 2 })
      remote_store.put("B", { "t" => 3 })
      sync.sync

      expect(remote_store.get("A")).to eq({ "t" => 2 })
      expect(local.get("B")).to eq({ "t" => 3 })
    end
  end
end
