# frozen_string_literal: true

require "open3"

# Tier 1 of the Ractor architecture (docs/ractor.md): every load-time constant
# under Relaton is global read-only content — deep-frozen and shareable, so
# every Ractor reads the same object. A constant that is not shareable raises
# `Ractor::IsolationError: can not access non-shareable objects in constant`
# the first time a worker reads it.
#
# The sweep runs in a clean subprocess: it loads every file under
# lib/relaton/** (flavors, crawlers, cli, render) and walks the constant
# table. Loading all of them inside the umbrella process would pre-load
# flavors the rest of this suite stubs.
RSpec.describe "Ractor tier 1 shareability" do
  # Constants that cannot be shareable, and why. Anything else on the list is
  # a regression: add the deep-freeze, not the allowlist entry.
  UNSHAREABLE_BY_DESIGN = {
    "Relaton::Bib::ItemShared::ATTRIBUTES" =>
      "a Proc (never shareable): a model-declaration body, read only while the " \
      "MAIN Ractor loads a model — Relaton.prepare! is what keeps it there",
    "Relaton::Bib::ItemShared::XML_BODY" =>
      "a Proc (never shareable): a model-declaration body, read only while the " \
      "MAIN Ractor loads a model — Relaton.prepare! is what keeps it there",
    # Objects with identity that are Context, not tier 1 — they move to a
    # Context slot in relaton#919 (the entry goes with it).
    "Relaton::Bsi::Scraper::HTTP" => "a GraphQL client object: Context (relaton#919)",
    "Relaton::Bsi::Scraper::Client" => "a GraphQL client object: Context (relaton#919)",
    "Relaton::Nist::PubsExport::PUBS_EXPORT" => "a URI with identity: a frozen String (relaton#919)",
  }.freeze

  LIB_DIR = File.expand_path("../../lib", __dir__)

  def run_in_clean_process(body)
    script = <<~RUBY
      $LOAD_PATH.replace(#{$LOAD_PATH.inspect})
      #{body}
    RUBY
    out, = Open3.capture2e({ "RELATON_LIB_DIR" => LIB_DIR },
                           RbConfig.ruby, "-e", script)
    out
  end

  it "keeps every load-time constant under Relaton shareable" do
    out = run_in_clean_process(<<~'RUBY')
      require "relaton"
      Dir.glob(File.join(ENV.fetch("RELATON_LIB_DIR"), "relaton/**/*.rb")).sort.each do |path|
        rel = path.sub(%r{\A.*/lib/}, "").sub(%r{\.rb\z}, "")
        next if rel.include?("/cli/frontend/dist")
        begin
          require rel
        rescue StandardError, LoadError
          nil
        end
      end

      seen = {}
      unshareable = []
      walk = lambda do |mod, depth|
        next if seen[mod.object_id] || depth > 3
        seen[mod.object_id] = true
        mod.constants(false).sort.each do |name|
          value = mod.const_get(name, false)
          unshareable << "#{mod}::#{name}" unless Ractor.shareable?(value)
          if value.is_a?(Module) && (!value.is_a?(Class) || depth < 2)
            walk.call(value, depth + 1)
          end
        end
      end
      walk.call(Relaton, 0)
      puts "UNSHAREABLE=#{unshareable.sort.inspect}"
    RUBY

    match = out.match(/^UNSHAREABLE=(\[.*\])$/)
    expect(match).not_to be_nil, "sweep did not run:\n#{out}"
    unshareable = eval(match[1]) # rubocop:disable Security/Eval
    expect(unshareable - UNSHAREABLE_BY_DESIGN.keys).to be_empty
  end

  it "keeps the constants on the fetch path shareable" do
    expect(Ractor.shareable?(Relaton::SCHEMA_VERSIONS)).to be true
    expect(Ractor.shareable?(Relaton::Db::Registry::SUPPORTED_GEMS)).to be true
    expect(Ractor.shareable?(Relaton::Context::SEALABLE)).to be true
    expect(Ractor.shareable?(Relaton::Db::Cache::EDITION_COMPONENTS)).to be true
    expect(Ractor.shareable?(Relaton::Db::Cache::LANGUAGE_COMPONENTS)).to be true
  end
end
