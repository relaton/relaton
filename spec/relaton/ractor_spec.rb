# frozen_string_literal: true

require "relaton/equivalence"
require "relaton/core/hit_collection"
require "relaton/gb/gb_scraper"
require "relaton/ieee/data_fetcher"
require "relaton/doi"
require "relaton/nist"
require "relaton/org/schemes"
require "relaton/evs"
require "relaton/itu/family_cache"
require "relaton/render/iso690/i18n"
require "relaton/un/token_generator"
require "relaton/w3c/safe_realize"
require "relaton/bsi"
require "relaton/bibcollection"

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

  # iso639's tables are plain mutable Hashes a worker cannot read, which made
  # the CSL converter's language lookup raise; they are made shareable at load
  # (lib/relaton/bib.rb).
  it "looks a language code up in a non-main Ractor" do
    ractor = Ractor.new { [Iso639["eng"].alpha2, Iso639["fre"].alpha2] }

    expect(ractor_result(ractor)).to eq %w[en fr]
  end

  it "keeps every iso639 table shareable" do
    tables = Iso639.constants.grep(/\ALanguagesBy/).map { |name| Iso639.const_get(name) }

    expect(tables).not_to be_empty
    expect(tables).to all(satisfy { |table| Ractor.shareable?(table) })
  end

  # bibtex-ruby keeps its parser and lexer defaults in class instance variables
  # that are not deep-frozen (a Hash holding an Array, a Hash of Regexps), which
  # a worker cannot read: `BibTeX.parse` raised, and with it the CSL/BibTeX
  # converters could not run in a worker at all. They are made shareable at load
  # (lib/relaton/bib.rb).
  it "parses BibTeX in a non-main Ractor (relaton#932)" do
    ractor = Ractor.new { BibTeX.parse("@misc{x, title={A}}").class.name }

    expect(ractor_result(ractor)).to eq "BibTeX::Bibliography"
  end

  it "keeps the bibtex parser and lexer tables shareable (relaton#932)" do
    tables = [BibTeX::Parser.defaults, BibTeX::Lexer.defaults, BibTeX::Lexer.patterns]

    expect(tables).to all(satisfy { |table| Ractor.shareable?(table) })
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

  it "builds the DOI agents in a worker (relaton#915)" do
    ractor = Ractor.new do
      [Relaton::Doi::Http.agent.class.name,
       Relaton::Doi::Crossref.agent.class.name,
       Relaton::Doi::Http.agent.equal?(Relaton::Doi::Http.agent)]
    end

    http, crossref, memoized = ractor_result(ractor)
    expect(http).to eq "Relaton::Core::HttpAgent"
    expect(crossref).to eq "Relaton::Core::HttpAgent"
    expect(memoized).to be true
  end

  it "gives each Ractor its own DOI agent (relaton#915)" do
    main_agent = Relaton::Doi::Http.agent
    ractor = Ractor.new { Relaton::Doi::Http.agent.class.name }

    expect(ractor_result(ractor)).to eq main_agent.class.name
    expect(Relaton::Doi::Http.agent).to equal(main_agent)
  end

  it "reads the NIST CSWP table in a worker (relaton#916)" do
    ractor = Ractor.new do
      Relaton::Nist::Cswp.reset!
      Relaton::Nist::Cswp.lookup("NIST CSWP 6(spa)").first
    end

    expect(ractor_result(ractor)).to eq :translation
  end

  it "resolves an org scheme in a worker (relaton#916)" do
    ractor = Ractor.new do
      [Relaton::Org::Schemes.bodies(:kinds).class.name,
       Relaton::Org::Schemes.excluded?("itu", "no-such-term")]
    end

    bodies, excluded = ractor_result(ractor)
    expect(bodies).to eq "Array"
    expect(excluded).to be false
  end

  it "builds the ITU null cache in a worker (relaton#916, relaton#921)" do
    ractor = Ractor.new do
      cache = Relaton::Itu::NullCache.instance
      [cache.class.name, cache.caching?, cache.equal?(Relaton::Itu::NullCache.instance)]
    end

    name, caching, memoized = ractor_result(ractor)
    expect(name).to eq "Relaton::Itu::NullCache"
    expect(caching).to be false
    expect(memoized).to be true
  end

  it "warns once per Ractor for a missing i18n pack (relaton#916)" do
    ractor = Ractor.new do
      i18n = Relaton::Render::Iso690::I18n
      i18n.send(:fallback_warn, "xx")
      warned = Relaton::Context.current.slots[:render_i18n_fallback_warned]
      [warned.keys, i18n.send(:fallback_warn, "xx")]
    end

    keys, again = ractor_result(ractor)
    expect(keys).to eq ["xx"]
    expect(again).to be_nil
  end

  it "keeps the W3C crawl state per Ractor (relaton#917, relaton#921)" do
    main_state = Relaton::W3c::SafeRealize.state

    ractor = Ractor.new do
      state = Relaton::W3c::SafeRealize.state
      Relaton::W3c::SafeRealize.reset!
      [state.equal?(Relaton::W3c::SafeRealize.state),
       Relaton::W3c::SafeRealize.skipped.class.name,
       Relaton::W3c::SafeRealize.governor.class.name]
    end

    same, skipped, governor = ractor_result(ractor)
    expect(same).to be true
    expect(skipped).to eq "Concurrent::Map"
    expect(governor).to eq "Relaton::W3c::Governor"
    expect(Relaton::W3c::SafeRealize.state).to equal(main_state)
  end

  it "reads the BSI scraper constants in a worker (relaton#918, relaton#919)" do
    surface = Relaton::Bsi::Scraper.surface

    expect(surface.client).to be_a GraphQL::Client
    expect(surface.document::GetProducts.name).to include "GetProducts"

    ractor = Ractor.new do
      [Relaton::Bsi::Scraper::ENDPOINT,
       Relaton::Bsi::Scraper::SCHEMA_PATH.frozen?,
       Relaton::Bsi::Scraper::DOCUMENT.include?("query GetProducts")]
    end

    endpoint, frozen, document = ractor_result(ractor)
    expect(endpoint).to start_with "https://shop-bsi.myshopify.com"
    expect(frozen).to be true
    expect(document).to be true
  end

  # lutaml-model adds these accessors to the class a model delegates to
  # (`model ItemData`) on first use, with a class_eval; Ruby 4.1 refuses that
  # from a worker Ractor on a class the main Ractor created (relaton#940).
  # Declared at load, lutaml-model finds them defined and adds nothing.
  it "declares the lutaml accessors on the delegated model classes (relaton#940)" do
    %i[lutaml_register lutaml_register= lutaml_parent lutaml_parent=
       lutaml_root lutaml_root=].each do |method_name|
      expect(Relaton::Bib::ItemData.method_defined?(method_name)).to be true
      expect(Relaton::Bibcollection.method_defined?(method_name)).to be true
      expect(Class.new(Relaton::Bib::ItemData).method_defined?(method_name)).to be true
    end
  end

  it "decodes the HTML entity names of an IEEE abstract in a worker" do
    ractor = Ractor.new do
      abstract = Struct.new(:abstract_type, :value)
        .new("Standard", "&ldquo;WiMAX&trade;&rdquo; &amp; &#8482;")
      articleinfo = Struct.new(:abstract).new([abstract])
      article = Struct.new(:articleinfo).new(articleinfo)
      volume = Struct.new(:article).new(article)
      doc = Struct.new(:volume).new(volume)
      Relaton::Ieee::IdamsParser.new(doc, nil).parse_abstract.map(&:content)
    end

    expect(ractor_result(ractor))
      .to eq ["\u201CWiMAX\u2122\u201D &amp; &#8482;"]
  end
end
