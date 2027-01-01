# frozen_string_literal: true

require "open3"

# These specs prove that registering the flavor processors does NOT eagerly
# load each flavor's heavy main file (`relaton/iso`, ...). The assertions run
# in a clean subprocess because the umbrella suite stubs
# `Relaton::Iso::Bibliography.get` and otherwise touches flavor code, which
# would pre-load `iso.rb` and mask the behaviour under test.
RSpec.describe "lazy flavor loading" do
  def marker = "LAZYLOAD_PASS"

  # Run a Ruby snippet in a fresh process that inherits this process's
  # $LOAD_PATH (so bundled gems and in-repo lib trees resolve) but none of its
  # loaded code. The snippet prints `marker` on success; anything else (a
  # NameError, an `abort "FAIL: ..."`) leaves it absent. Returns combined
  # stdout+stderr, which may carry unrelated log noise — assertions tolerate it.
  #
  # Spawns via an Open3 arg array (no shell), so it works identically on POSIX
  # and Windows — shelling out with Shellwords escaping breaks under cmd.exe.
  def run_in_clean_process(body)
    script = <<~RUBY
      $LOAD_PATH.replace(#{$LOAD_PATH.inspect})
      #{body}
      print "#{marker}"
    RUBY
    out, = Open3.capture2e(RbConfig.ruby, "-e", script)
    out
  end

  it "registers the ISO processor without loading the heavy iso.rb" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      Relaton::Db::Registry.instance
      unless defined?(Relaton::Iso::Processor)
        abort "FAIL: Iso::Processor was not registered"
      end
      if Relaton::Iso.const_defined?(:Bibliography, false)
        abort "FAIL: Iso::Bibliography was eagerly loaded"
      end
    RUBY
    expect(out).to include(marker)
  end

  # CEN's processor used to `require_relative "../cen"` at file load, so simply
  # building the registry pulled in the HTTP stack, isoics and pubid.
  it "registers the CEN processor without loading the heavy cen.rb" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      Relaton::Db::Registry.instance
      unless defined?(Relaton::Cen::Processor)
        abort "FAIL: Cen::Processor was not registered"
      end
      if Relaton::Cen.const_defined?(:Bibliography, false)
        abort "FAIL: Cen::Bibliography was eagerly loaded"
      end
      abort "FAIL: pubid was eagerly loaded" if defined?(Pubid::CenCenelec)
    RUBY
    expect(out).to include(marker)
  end

  it "resolves prefixes to processors without loading the heavy flavor" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      procs = Relaton::Db::Registry.instance.processors_by_prefix("ISO/IEC")
      abort "FAIL: no processors for ISO/IEC" if procs.empty?
      if Relaton::Iso.const_defined?(:Bibliography, false)
        abort "FAIL: Iso::Bibliography was eagerly loaded"
      end
    RUBY
    expect(out).to include(marker)
  end

  it "loads the heavy iso.rb lazily once a processor method needs it" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      proc = Relaton::Db::Registry.instance.processor_by_ref("ISO 19115")
      abort "FAIL: pre-loaded" if Relaton::Iso.const_defined?(:Bibliography, false)
      proc.grammar_hash # triggers require_relative "../iso"
      abort "FAIL: not loaded after use" unless Relaton::Iso.const_defined?(:Bibliography, false)
    RUBY
    expect(out).to include(marker)
  end

  it "clears caches with no flavor preloaded (remove_index_file self-loads)" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      db = Relaton::Db.new(nil, nil)
      db.clear # iterates every processor's remove_index_file
    RUBY
    expect(out).to include(marker)
  end

  # grammar_hash is reachable cold via Db#fetch -> Cache.grammar_hash; every
  # processor's grammar_hash must self-load its constants (incl. Digest).
  it "computes grammar_hash on the cold path for representative flavors" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      reg = Relaton::Db::Registry.instance
      %w[ISO IEC ETSI CEN].each do |type|
        hash = reg.by_type(type).grammar_hash
        abort "FAIL: \#{type} grammar_hash" unless hash.is_a?(String) && !hash.empty?
      end
    RUBY
    expect(out).to include(marker)
  end

  # from_yaml is reachable cold via Db cache reads (deserialize without a prior
  # fetch), so every processor's from_yaml must self-load its Item constant.
  # ecma/gb regressed here when the registry stopped eager-loading flavors.
  it "deserializes from_yaml on the cold path without preloading the flavor" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/db"
      reg = Relaton::Db::Registry.instance
      yaml = "docid:\\n  - id: X 1\\n    type: T\\n    primary: true\\n"
      %w[relaton_ecma relaton_gb].each do |short|
        begin
          reg.find_processor(short).from_yaml(yaml)
        rescue NameError => e
          abort "FAIL: \#{short} from_yaml NameError: \#{e.message}"
        rescue StandardError
          # parse/validation errors are fine — we only guard against NameError
        end
      end
    RUBY
    expect(out).to include(marker)
  end

  it "loads relaton/core/escape without the HTML entity table" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton/core/escape"
      abort "FAIL: lutaml was eagerly loaded" if defined?(Lutaml)
      if Relaton::Core::Escape.respond_to?(:decode_html_entity_names)
        abort "FAIL: the HTML entity names were eagerly loaded"
      end
    RUBY
    expect(out).to include(marker)
  end

  # relaton#1014: after `require "relaton"` every flavor namespace is a lazy
  # module (Relaton::LazyFlavor), so reopening it in a processor file never
  # fires a top-level autoload. Registering the processors and resolving one
  # by type load no flavor model tree.
  it "registers every processor after require relaton without loading a " \
     "flavor file" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      registry = Relaton::Db::Registry.instance
      expected = Relaton::Db::Registry::SUPPORTED_GEMS.size
      unless registry.processors.size == expected
        abort "FAIL: \#{registry.processors.size} of \#{expected} processors registered"
      end
      unless Relaton::FLAVOR_PATHS.values.sort == Relaton::Db::Registry::SUPPORTED_GEMS.sort
        abort "FAIL: FLAVOR_PATHS and SUPPORTED_GEMS differ"
      end
      loaded = Relaton::FLAVOR_PATHS.values.select do |path|
        $LOADED_FEATURES.any? { |feature| feature.end_with?("/\#{path}.rb") }
      end
      abort "FAIL: flavor files loaded: \#{loaded.inspect}" unless loaded.empty?
    RUBY
    expect(out).to include(marker)
  end

  it "resolves a processor by type after require relaton without loading " \
     "its flavor" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      proc = Relaton::Db::Registry.instance.by_type("ISO")
      abort "FAIL: not the ISO processor" unless proc.is_a?(Relaton::Iso::Processor)
      if Relaton::Iso.const_defined?(:Bibliography, false)
        abort "FAIL: iso.rb was loaded by the lookup"
      end
    RUBY
    expect(out).to include(marker)
  end

  it "parses a bibdata after require relaton loading only its flavor" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      xml = <<~XML
        <bibdata type="standard">
          <docidentifier primary="true" type="ISO">ISO 9001:2015</docidentifier>
          <title>Quality management</title>
        </bibdata>
      XML
      item = Relaton.parse_bibdata(xml)
      abort "FAIL: not an ISO item: \#{item.class}" unless item.is_a?(Relaton::Iso::ItemData)
      loaded = Relaton::FLAVOR_PATHS.values.select do |path|
        $LOADED_FEATURES.any? { |feature| feature.end_with?("/\#{path}.rb") }
      end
      abort "FAIL: loaded \#{loaded.inspect}" unless loaded == ["relaton/iso"]
    RUBY
    expect(out).to include(marker)
  end

  it "loads a lazy flavor on its first constant or module method" do
    out = run_in_clean_process(<<~RUBY)
      require "relaton"
      abort "FAIL: pre-loaded" if Relaton::Gb.const_defined?(:Bibliography, false)
      abort "FAIL: wrong name" unless Relaton::Gb.name == "Relaton::Gb"
      abort "FAIL: loaded on module reference" if Relaton::Gb.const_defined?(:Bibliography, false)
      hash = Relaton::Gb.grammar_hash
      abort "FAIL: method_missing did not load" unless hash.is_a?(String) && !hash.empty?
      abort "FAIL: constant not loaded" unless Relaton::Gb.const_defined?(:Bibliography, false)
      abort "FAIL: respond_to? of grammar_hash" unless Relaton::Gb.respond_to?(:grammar_hash)
      abort "FAIL: cie was loaded" if Relaton::Cie.const_defined?(:Bibliography, false)
      begin
        Relaton::Cie::NoSuchConstant
        abort "FAIL: no NameError for a missing constant"
      rescue NameError
      end
      abort "FAIL: respond_to? of a missing method" if Relaton::Ecma.respond_to?(:no_such_method_1014)
      begin
        Relaton::Ecma.no_such_method_1014
        abort "FAIL: no NoMethodError for a missing method"
      rescue NoMethodError
      end
    RUBY
    expect(out).to include(marker)
  end
end
