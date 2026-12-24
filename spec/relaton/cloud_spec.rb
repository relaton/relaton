# frozen_string_literal: true

require "spec_helper"
require "json"
require "tmpdir"

# The canonical conformance fixtures of the relaton-cloud-store work hub.
FIXTURE_ROOT = ENV["RELATON_CLOUD_FIXTURES"] ||
               File.expand_path("../../../TODO.relaton-cloud-store/fixtures", __dir__)

# These examples exercise the `Lutaml::Store` source layer, which ships with
# the `lutaml` gem (built in since 0.12.23). The guard is evaluated lazily so
# the gem's autoloads have run by the time examples execute.
def sources_available?
  require "lutaml/store"
  defined?(Lutaml::Store::Source) ? true : false
end

RSpec.describe Relaton::Cloud do
  let(:fixture_dir) { FIXTURE_ROOT }

  before do
    skip "Lutaml::Store source layer not available" unless sources_available?
  end

  def rest_over_fixtures
    manifest_body = File.read(File.join(fixture_dir, "manifest.json"))
    manifest = JSON.parse(manifest_body)
    routes = { "collections/fixtures/manifest" => manifest_body }
    manifest["entries"].each do |e|
      routes["collections/fixtures/entries/#{Lutaml::Store::Source.encode_key(e['key'])}"] =
        File.read(File.join(fixture_dir, e["location"]))
    end
    described_class.source(
      base_url: "https://cloud.test", collection: "fixtures",
      transport: lambda do |uri, _h|
        path = uri.path.sub(%r{\A/}, "")
        routes.key?(path) ? { status_code: 200, headers: {}, body: routes[path] } :
          { status_code: 404, headers: {}, body: "" }
      end
    )
  end

  it "reads a record through the cloud contract" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    body = described_class.read("RFC 7231", source: rest_over_fixtures)
    expect(body).to include("RFC7231")
  end

  it "returns typed records with a caller-declared model" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    record = Class.new(Lutaml::Model::Serializable) do
      attribute :id, :string
    end
    got = described_class.get("RFC 7231", record, source: rest_over_fixtures)
    expect(got.id).to eq("RFC7231")
  end

  it "fetches a record by reference into a real Relaton model" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    # v3 models declare ItemData as their deserialization target — the
    # record's data object, exactly what Relaton::Db builds Items from.
    item = described_class.fetch("RFC 7231", Relaton::Bib::Item, source: rest_over_fixtures)
    expect(item).to be_a(Relaton::Bib::ItemData)
    expect(item.id).to eq("RFC7231")
    expect(item.docidentifier.first.content).to eq("RFC 7231")
  end

  it "fetches through an explicit local package cache, write-through" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    cache = Lutaml::Store::Source.for(:directory, path: File.join(Dir.mktmpdir, "cache"))
    item = described_class.fetch("RFC 7231", Relaton::Bib::Item,
                                 source: rest_over_fixtures, cache: cache)
    expect(item.id).to eq("RFC7231")
    # the cache holds the record for the next, offline call
    offline = described_class.fetch("RFC 7231", Relaton::Bib::Item,
                                    source: Lutaml::Store::Source.for(
                                      :rest, base_url: "https://unreachable.test",
                                      collection: "fixtures",
                                      transport: ->(_u, _h) { raise SocketError, "offline" }
                                    ), cache: cache)
    expect(offline.id).to eq("RFC7231")
  end

  it "keeps serving fetches offline once the local package holds the record" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    cache = Lutaml::Store::Source.for(:directory, path: File.join(Dir.mktmpdir, "cache"))
    described_class.fetch("RFC 7231", Relaton::Bib::Item,
                          source: rest_over_fixtures, cache: cache)
    offline = described_class.fetch(
      "RFC 7231", Relaton::Bib::Item,
      source: Lutaml::Store::Source.for(
        :rest, base_url: "https://unreachable.test", collection: "fixtures",
        transport: ->(_u, _h) { raise SocketError, "offline" }
      ), cache: cache
    )
    expect(offline.id).to eq("RFC7231")
  end

  it "raises NotFoundError for an unknown reference" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    expect { described_class.fetch("RFC 9999", Relaton::Bib::Item, source: rest_over_fixtures) }
      .to raise_error(Lutaml::Store::NotFoundError, /unknown reference/)
  end

  it "resolves a docid reference to the storage key through the manifest" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    source = rest_over_fixtures
    # the fixture keys ARE the docids here; both spellings resolve
    expect(described_class.resolve_key("RFC 7231", source: source)).to eq("RFC 7231")
    expect(described_class.resolve_key("rfc 7231", source: source)).to eq("RFC 7231")
    expect(described_class.resolve_key("RFC 9999", source: source)).to be_nil
  end

  it "pulls a whole collection into a GCR-style local package" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    into = Dir.mktmpdir
    local = described_class.pull(source: rest_over_fixtures, into: into, collection: "ietf")

    expect(local.keys).to include("RFC 7231")
    expect(File).to exist(File.join(into, "ietf", "manifest.json"))
    # the pulled package reads back as an ordinary local source
    same = described_class.local(File.join(into, "ietf"))
    expect(same.read("RFC 7231")).to include("RFC7231")
  end

  it "builds a read-through repository over the cloud and a local cache" do
    skip "conformance fixtures not found at #{fixture_dir}" unless File.directory?(fixture_dir)

    source = rest_over_fixtures
    cache = File.join(Dir.mktmpdir, "cache")
    repo = described_class.repository(
      base_url: "https://cloud.test", collection: "fixtures", cache_path: cache,
      transport: source.options[:transport]
    )
    expect(repo.read("RFC 7231")).to include("RFC7231")
  end

  describe ".store and .store_fetch (the store protocol adapter)" do
    include WebMock::API

    after { WebMock.reset! }

    it "reads a record through the store adapter by its canonical key" do
      record = Class.new(Lutaml::Model::Serializable) do
        attribute :id, :string
      end
      stub_request(:get, "https://api.relaton.org/v3/store/objects/RFC%208446")
        .to_return(status: 200, body: '{"id":"RFC7231"}')
      adapter = described_class.store(base_url: "https://api.relaton.org")
      got = described_class.store_fetch("RFC 8446", record, adapter: adapter)
      expect(got.id).to eq("RFC7231")
    end

    it "raises NotFoundError for an unknown store key" do
      stub_request(:get, "https://api.relaton.org/v3/store/objects/NOPE")
        .to_return(status: 404, body: "")
      adapter = described_class.store(base_url: "https://api.relaton.org")
      record = Class.new(Lutaml::Model::Serializable)
      expect { described_class.store_fetch("NOPE", record, adapter: adapter) }
        .to raise_error(Lutaml::Store::NotFoundError, /unknown key/)
    end
  end
end
