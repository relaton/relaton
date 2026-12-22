# frozen_string_literal: true

require "relaton/equivalence"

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
end
