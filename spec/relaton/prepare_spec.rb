# frozen_string_literal: true

require "open3"
require "relaton"

# Relaton.prepare! is the explicit eager-load API of the Ractor architecture
# (docs/ractor.md): flavor code must be loaded in the MAIN Ractor, before any
# worker spawns. These specs assert what it loads and what it leaves alone.
#
# The loading assertions run in a clean subprocess: the umbrella suite itself
# registers every processor and touches flavor code, which would preload the
# very files these examples are about (the same reason lazy_loading_spec.rb
# shells out).
WINDOWS_RACTOR = /mingw|mswin|windows/.match?(Gem::Platform.local.os) || false

RSpec.describe "Relaton.prepare!" do
  def marker = "PREPARE_PASS"

  # Run a Ruby snippet in a fresh process that inherits this process's
  # $LOAD_PATH but none of its loaded code. Prints the marker on success; the
  # snippet prints its findings before it.
  def run_in_clean_process(body)
    script = <<~RUBY
      $LOAD_PATH.replace(#{$LOAD_PATH.inspect})
      #{body}
      print "#{marker}"
    RUBY
    out, = Open3.capture2e(RbConfig.ruby, "-e", script)
    out
  end

  it "loads every registered flavor and leaves no pending autoload" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      registered = Relaton::Db::Registry.instance.processors.size
      prepared = Relaton.prepare!
      pending = Relaton.constants(false).map { |name| Relaton.autoload?(name) }.compact
      puts "REGISTERED=\#{registered} PREPARED=\#{prepared.size} PENDING=\#{pending.inspect}"
    RUBY

    expect(out).to match(/REGISTERED=(\d+) PREPARED=\1 PENDING=\[\]/)
    expect(out).to end_with(marker)
  end

  it "loads only the flavors it is given" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      registry = Relaton::Db::Registry.instance
      before = $LOADED_FEATURES.size
      Relaton.prepare!(:iso)
      named = $LOADED_FEATURES.size - before
      Relaton.prepare!
      everything = $LOADED_FEATURES.size - before
      puts "NAMED=\#{named} EVERYTHING=\#{everything} FLAVORS=\#{registry.processors.size}"
    RUBY

    match = out.match(/NAMED=(\d+) EVERYTHING=(\d+) FLAVORS=(\d+)/)
    expect(match).not_to be_nil, "prepare! did not report:\n#{out}"
    named, everything, flavors = match.captures.map(&:to_i)
    expect(named).to be < everything
    # Every flavor brings at least its own top-level file.
    expect(everything).to be >= flavors
    expect(out).to end_with(marker)
  end

  it "is idempotent and answers the prepared processors" do
    expect(Relaton.prepare!(:iso)).to eq [:relaton_iso]
    expect(Relaton.prepare!(:iso)).to eq [:relaton_iso]
  end

  it "refuses an unknown flavor" do
    expect { Relaton.prepare!(:no_such_flavor) }
      .to raise_error(ArgumentError, /unknown flavor no_such_flavor/)
  end

  # Ruby's Windows Ractor support is experimental and its scheduler hangs on
  # the parallel path — the same gate spec/relaton/ractor_spec.rb uses.
  it "lets a worker run the prepared cold path without loading anything",
     if: RUBY_ENGINE == "ruby" && defined?(Ractor) && !WINDOWS_RACTOR do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      Relaton.prepare!(:itu, :nist, :plateau, :iso)
      worker = Ractor.new do
        readings = [
          Relaton::Itu::INDEXFILE,
          Relaton::Nist::INDEXFILE,
          Relaton::Plateau::INDEXFILE,
          Relaton::Plateau::PAGES_URL,
          Relaton::Db::Cache::EDITION_COMPONENTS,
          Relaton::Iso::Doctype::TYPES,
        ]
        "READ \#{readings.size}: \#{Relaton::Iso::Processor.new.grammar_hash[0, 6]}"
      rescue StandardError => e
        "FAIL \#{e.class}: \#{e.message}"
      end
      # Ruby 4.0 renamed Ractor#take to Ractor#value.
      puts worker.respond_to?(:value) ? worker.value : worker.take
    RUBY

    expect(out).to match(/READ 6: [0-9a-f]{6}/)
    expect(out).to end_with(marker)
  end

  # relaton#940: on Ruby 4.1 the first `from_xml` in a worker raised. The
  # delegated classes had no `lutaml_register` accessors (lutaml-model adds
  # them to the class on first use with a class_eval, refused from a worker)
  # and the model classes' seed methods had not been compiled in the main
  # Ractor (lutaml-model compiles them on the first transform). `prepare!`
  # now publishes the model state from main, and the accessors are declared
  # at load.
  it "lets a worker parse a bibdata in a clean process (relaton#940)",
     if: RUBY_ENGINE == "ruby" && defined?(Ractor) && !WINDOWS_RACTOR do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      Relaton.prepare!
      puts "MODELS \#{Relaton.publish_model_state}"
      xml = '<bibdata type="standard"><title type="main" format="text/plain">T</title>' \\
        '<docidentifier type="ISO">ISO 9001</docidentifier><docnumber>9001</docnumber>' \\
        '<version><draft>1</draft></version><language>en</language><script>Latn</script>' \\
        '<status><stage>60</stage><substage>60</substage></status>' \\
        '<copyright><from>2026</from><owner><organization><name>ISO</name>' \\
        '</organization></owner></copyright></bibdata>'
      worker = Ractor.new(xml) do |data|
        "PARSED \#{Relaton::BibdataParser.parse(data).class.name}"
      rescue StandardError => e
        "FAIL \#{e.class}: \#{e.message}"
      end
      # Ruby 4.0 renamed Ractor#take to Ractor#value.
      puts worker.respond_to?(:value) ? worker.value : worker.take
    RUBY

    expect(out).to match(/PARSED Relaton::Iso::ItemData/)
    expect(out).to match(/MODELS [1-9]\d*/)
    expect(out).to end_with(marker)
  end
end
