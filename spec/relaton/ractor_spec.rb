# frozen_string_literal: true

require "relaton/equivalence"
require "relaton/core/hit_collection"
require "relaton/gb/gb_scraper"

# Ruby's Windows Ractor support is experimental and its scheduler hangs
# on the parallel path; gate these specs to non-Windows.
WINDOWS_RACTOR = /mingw|mswin|windows/.match?(Gem::Platform.local.os) || false

RSpec.describe "Ractor safety",
               if: RUBY_ENGINE == "ruby" && defined?(Ractor) && !WINDOWS_RACTOR do
  # Ruby 4.0 renamed Ractor#take to Ractor#value.
  def ractor_result(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  it "registers the flavor processors in a non-main Ractor" do
    ractor = Ractor.new do
      registry = Relaton::Db::Registry.instance
      [registry.processors.size,
       registry.find_processor(:relaton_iso).class.name]
    end

    size, iso = ractor_result(ractor)
    expect(size).to eq Relaton::Db::Registry.instance.processors.size
    expect(iso).to eq "Relaton::Iso::Processor"
  end

  it "reads the processor class in a worker without re-requiring its file" do
    Relaton::Db::Registry.instance
    ractor = Ractor.new do
      [Relaton::Db::Registry.instance.send(:processor_class, "relaton/iso").name,
       Relaton.autoload?(:Iso)]
    end

    klass, pending = ractor_result(ractor)
    expect(klass).to eq "Relaton::Iso::Processor"
    expect(pending).to be_nil
  end

  it "gives each Ractor its own registry instance" do
    ractor = Ractor.new do
      registry = Relaton::Db::Registry.instance
      [registry.equal?(Relaton::Db::Registry.instance),
       registry.processors.frozen?]
    end

    same_instance, frozen = ractor_result(ractor)
    expect(same_instance).to be true
    expect(frozen).to be false
  end

  it "builds a Db in a non-main Ractor" do
    ractor = Ractor.new { Relaton::Db.new(nil, nil).class.name }

    expect(ractor_result(ractor)).to eq "Relaton::Db"
  end

  it "gives each Ractor its own configuration" do
    ractor = Ractor.new do
      config = Relaton::Db.configuration
      config.api_timeout = 99
      config.api_timeout
    end

    expect(ractor_result(ractor)).to eq 99
    expect(Relaton::Db.configuration.api_timeout).not_to eq 99
  end

  it "reads the schema versions in a non-main Ractor" do
    ractor = Ractor.new do
      versions = Relaton.schema_versions
      [versions.keys.size, versions.fetch("relaton-model-iso")]
    end

    size, iso_version = ractor_result(ractor)
    expect(size).to eq Relaton.schema_versions.keys.size
    expect(iso_version).to eq Relaton.schema_versions.fetch("relaton-model-iso")
  end

  it "gives each Ractor its own index pool and configuration" do
    ractor = Ractor.new do
      [Relaton::Index.pool.class.name, Relaton::Index.config.class.name,
       Relaton::Index.pool.equal?(Relaton::Index.pool)]
    end

    pool_class, config_class, same_pool = ractor_result(ractor)
    expect(pool_class).to eq "Relaton::Index::Pool"
    expect(config_class).to eq "Relaton::Index::Config"
    expect(same_pool).to be true
  end

  it "gives each Ractor its own logger configuration" do
    ractor = Ractor.new do
      config = Relaton::Logger.configuration
      log = Relaton::Logger::Log.new(nil, levels: %i[info warn])
      [config.class.name, log.levels.to_a.sort]
    end

    config_class, levels = ractor_result(ractor)
    expect(config_class).to eq "Relaton::Logger::Configuration"
    expect(levels).to eq [1, 2]
  end

  it "gives each Ractor its own equivalence tables" do
    ractor = Ractor.new { Relaton::Equivalence.tables.class.name }

    expect(ractor_result(ractor)).to eq "Array"
  end

  it "keeps the global read-only tier shareable" do
    expect(Ractor.shareable?(Relaton::SCHEMA_VERSIONS)).to be true
    expect(Ractor.shareable?(Relaton::Db::Registry::SUPPORTED_GEMS)).to be true
  end

  it "keeps each Ractor's Context isolated" do
    Relaton::Context.current.reset(:ractor_spec_probe)
    ractor = Ractor.new do
      context = Relaton::Context.current
      context.set(:ractor_spec_probe, :from_worker)
      context.equal?(Relaton::Context.current)
    end

    expect(ractor_result(ractor)).to be true
    expect(Relaton::Context.current.fetch(:ractor_spec_probe) { :missing }).to eq :missing
  end

  it "adopts a sealed configuration snapshot in a non-main Ractor" do
    Relaton::Db.configure { |c| c.api_timeout = 13 }
    snapshot = Relaton::Context.seal

    ractor = Ractor.new(snapshot) do |sealed|
      Relaton::Context.adopt(sealed)
      config = Relaton::Db.configuration
      config.api_timeout = 42
      config.api_timeout
    end

    expect(ractor_result(ractor)).to eq 42
    expect(Relaton::Db.configuration.api_timeout).to eq 13
    expect(Relaton::Db.configuration).not_to be_frozen
  ensure
    Relaton::Db.reset_configuration!
    Relaton::Context.current.reset(:ractor_spec_probe)
  end

  it "parses through the per-Ractor pubid memo in a non-main Ractor" do
    require "pubid"
    Relaton::Core::Processor.cached_pubid(::Pubid::Iso::Identifier, "ISO 19115-1:2014")

    ractor = Ractor.new do
      parsed = Relaton::Core::Processor.cached_pubid(::Pubid::Iso::Identifier,
                                                     "ISO 19115-1:2014")
      [parsed.to_s, Relaton::Core::Processor.pubid_memo[:entries].size]
    end

    parsed, entries = ractor_result(ractor)
    expect(parsed).to eq "ISO 19115-1:2014"
    expect(entries).to eq 1
  end

  it "parses and serializes a bibliographic item in a non-main Ractor" do
    ractor = Ractor.new do
      item = Relaton::Bib::Item.from_yaml(<<~YAML)
        ---
        id: ISO 19115-1:2014
        schema_version: v1.5.6
        type: standard
        title:
        - language: eng
          content: Geographic information
          type: main
      YAML
      item.to_yaml.include?("ISO 19115-1:2014")
    end

    expect(ractor_result(ractor)).to be true
  end

  it "runs several Ractors concurrently with the same answers" do
    reference = Ractor.new do
      registry = Relaton::Db::Registry.instance
      [registry.processors.size,
       Relaton.schema_versions.keys.size,
       Relaton::Db.new(nil, nil).class.name]
    end
    expected = ractor_result(reference)

    results = Array.new(4) do
      ractor = Ractor.new do
        registry = Relaton::Db::Registry.instance
        [registry.processors.size,
         Relaton.schema_versions.keys.size,
         Relaton::Db.new(nil, nil).class.name]
      end
      ractor_result(ractor)
    end

    expect(results).to all(eq(expected))
  end

  it "builds a Hit collection in a non-main Ractor (relaton#899)" do
    ractor = Ractor.new do
      hits = Relaton::Core::HitCollection.new("ref")
      hits << Relaton::Core::Hit.new({ code: "CC 18001" }, hits)
      selected = hits.select { true }
      [selected.size, selected.first.hit_collection.equal?(selected)]
    end

    expect(ractor_result(ractor)).to eq [1, true]
  end

  it "keeps the GB scraper STAGES table shareable (relaton#901)" do
    expect(Ractor.shareable?(Relaton::Gb::Scraper::STAGES)).to be true
  end

  it "builds the GB scraper agent in a non-main Ractor (relaton#900)" do
    ractor = Ractor.new { Relaton::Gb::GbScraper.agent.class.name }

    expect(ractor_result(ractor)).to eq "Relaton::Core::HttpAgent"
  end

  it "delivers fetch_async inline in a non-main Ractor (relaton#903)" do
    ractor = Ractor.new do
      db = Relaton::Db.new(nil, nil)
      db.define_singleton_method(:fetch) { |ref, _year, _opts| "item:#{ref}" }
      delivered = nil
      db.fetch_async("ISO 9001", nil, {}) { |item| delivered = item }
      delivered
    end

    expect(ractor_result(ractor)).to eq "item:ISO 9001"
  end

  it "reads a prepared flavor's constants in a worker (relaton#912)" do
    Relaton.prepare!(:itu, :nist, :plateau)

    ractor = Ractor.new do
      [Relaton::Itu::INDEXFILE, Relaton::Nist::INDEXFILE,
       Relaton::Plateau::INDEXFILE, Relaton::Plateau::PAGES_URL,
       Relaton::Nist::Cswp::LANGUAGES.size]
    end

    itu, nist, plateau, pages, languages = ractor_result(ractor)
    expect([itu, nist, plateau]).to all(eq "index-v2")
    expect(pages).to start_with "https://relaton.github.io/relaton-data-plateau/"
    expect(languages).to eq 13
  end

  it "reads the Db cache components in a worker (relaton#914)" do
    ractor = Ractor.new do
      [Relaton::Db::Cache::EDITION_COMPONENTS.size,
       Relaton::Db::Cache::LANGUAGE_COMPONENTS]
    end

    size, languages = ractor_result(ractor)
    expect(size).to eq 7
    expect(languages).to eq %w[language languages]
  end

  it "seals a configuration in a non-main Ractor (relaton#914)" do
    # Resolve the autoloads in the main Ractor: a worker must not load gem
    # code (docs/ractor.md) — these are the three configuration entry points
    # whose slots Context.seal publishes.
    Relaton::Db.configuration
    Relaton::Index.config
    Relaton::Sdo.configuration

    ractor = Ractor.new do
      Relaton::Db.configuration
      Relaton::Index.config
      Relaton::Sdo.configuration
      Relaton::Context.seal.keys
    end

    expect(ractor_result(ractor))
      .to eq %i[db_configuration index_config sdo_configuration]
  end
end
