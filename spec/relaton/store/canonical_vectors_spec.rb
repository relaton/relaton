# frozen_string_literal: true

require "json"

# The store protocol's canonical serialization vectors (relaton#555): the
# digest the API computes (relaton-api-js#160, lib/store_protocol.ts) and the
# digest `Lutaml::Store`'s Protocol computes must be the same token, or every
# conditional read and sync decision breaks. The same fixture ships with the
# TypeScript usage library (relaton-ts#28).
RSpec.describe "store protocol canonical vectors" do
  vectors = JSON.parse(File.read(File.expand_path("store_canonical_vectors.json", __dir__)))

  vectors["vectors"].each do |vector|
    it "matches the canonical bytes and digest of #{vector['name']}" do
      expect(Lutaml::Store::Protocol.canonical_bytes(vector["value"])).to eq(vector["canonical"])
      expect(Lutaml::Store::Protocol.digest(vector["value"])).to eq(vector["digest"])
    end
  end
end
