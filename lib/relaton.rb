# frozen_string_literal: true

# Entry point for the single combined `relaton` gem. Each flavor namespace is
# a lazy module: referencing a constant or module method of it the first time
# triggers `require "relaton/<flavor>"`, loading that flavor's code on demand
# rather than at `require "relaton"`. When adding a flavor, add it to
# FLAVOR_PATHS below (and to Db::Registry::SUPPORTED_GEMS).
require_relative "relaton/version"
require_relative "relaton/context"
require_relative "relaton/lazy_flavor"
require "moxml"

# YAML through stdlib Psych. The former yeptris drop-in rebind
# (require "yeptris/psych/drop_in") replaced ::Psych for the WHOLE
# host process: every gem that later loaded YAML — glossarist/iev's
# ISO 639 table, metanorma-cli's collections, anything psych-lenient
# — silently changed engine, and yeptris 0.6.28.4 diverges from psych
# (block-scalar headers at column 1, permitted_classes ignored; see
# yeptris-ruby#258). A library must never rebind global constants;
# the namespaced Yeptris::Psych API remains the opt-in path for hosts
# that want it.
require "yaml"

module Relaton
  autoload :Logger, "relaton/logger"
  autoload :Profile, "relaton/profile"
  autoload :Diagnostics, "relaton/diagnostics"
  autoload :Log, "relaton/log"
  autoload :Equivalence, "relaton/equivalence"
  autoload :Core, "relaton/core"
  autoload :Json, "relaton/json"
  autoload :Index, "relaton/index"
  autoload :ApiClient, "relaton/api_client"
  autoload :Store, "relaton/store"
  autoload :Bib, "relaton/bib"
  # The flavor namespaces (relaton#1014): `Relaton::Iso`, `Relaton::Gb`, ...
  # are lazy namespace modules (`Relaton::LazyFlavor`), not `autoload`
  # entries. A processor file reopens its flavor module to define
  # `Processor`; reopening a `Relaton.autoload`ed module fired the autoload
  # and loaded the whole flavor model tree, so the first
  # `Db::Registry.instance` loaded every flavor. Each module loads its file
  # on the first missing constant (`Relaton::Iso::Bibliography`) or module
  # method (`Relaton::Iso.grammar_hash`).
  FLAVOR_PATHS = {
    ThreeGpp: "relaton/3gpp",
    Adobe: "relaton/adobe",
    Ansi: "relaton/ansi",
    Niso: "relaton/niso",
    Astm: "relaton/astm",
    Asme: "relaton/asme",
    Aami: "relaton/aami",
    Api: "relaton/api",
    Amca: "relaton/amca",
    Ashrae: "relaton/ashrae",
    AsdStan: "relaton/asd_stan",
    Aia: "relaton/aia",
    Csa: "relaton/csa",
    Nema: "relaton/nema",
    Arxiv: "relaton/arxiv",
    Bipm: "relaton/bipm",
    Calconnect: "relaton/calconnect",
    Ccsds: "relaton/ccsds",
    Cen: "relaton/cen",
    Cie: "relaton/cie",
    Ecma: "relaton/ecma",
    Etsi: "relaton/etsi",
    Easc: "relaton/easc",
    Eu: "relaton/eu",
    Evs: "relaton/evs",
    Gost: "relaton/gost",
    Iana: "relaton/iana",
    Iala: "relaton/iala",
    Ieee: "relaton/ieee",
    Ietf: "relaton/ietf",
    Iho: "relaton/iho",
    Isbn: "relaton/isbn",
    Iso: "relaton/iso",
    Itu: "relaton/itu",
    Jcgm: "relaton/jcgm",
    Nist: "relaton/nist",
    Oasis: "relaton/oasis",
    Oiml: "relaton/oiml",
    Omg: "relaton/omg",
    Sae: "relaton/sae",
    Un: "relaton/un",
    W3c: "relaton/w3c",
    Xsf: "relaton/xsf",
    Wmo: "relaton/wmo",
    Bsi: "relaton/bsi",
    Bsh: "relaton/bsh",
    Gb: "relaton/gb",
    Iec: "relaton/iec",
    Jis: "relaton/jis",
    Ogc: "relaton/ogc",
    Plateau: "relaton/plateau",
    Doi: "relaton/doi",
  }.freeze

  FLAVOR_PATHS.each do |name, path|
    mod = if const_defined?(name, false)
            const_get(name, false)
          else
            const_set(name, Module.new)
          end
    LazyFlavor.register mod, path
  end
  LazyFlavor::PATHS.freeze
  autoload :Sdo, "relaton/sdo"
  autoload :Cloud, "relaton/cloud"
  autoload :VProfile, "relaton/vprofile"
  autoload :Org, "relaton/org"
  autoload :Bibdata, "relaton/bibdata"
  autoload :BibdataParser, "relaton/bibdata_parser"

  # Parse a bibdata/bibitem XML string and dispatch it to the flavor
  # processor its first docidentifier names (relaton#593) — the library
  # level entry the CLI's `parse_xml` delegates to.
  #
  #   item = Relaton.parse_bibdata(File.read("bibdata.xml"))
  #
  # @param xml [String, nil] a bibdata or bibitem, in any namespace
  # @return [Relaton::Core::BibliographicItem, nil] nil when unreadable
  def self.parse_bibdata(xml)
    BibdataParser.parse(xml)
  end

  def self.parse_bibdata_from_yaml(hash)
    BibdataParser.parse_yaml(hash)
  end

  # Global PubID prefix register (relaton-db#103). Maps an SDO document-ID
  # prefix to the flavor module(s) that own it. Conflicting prefixes (e.g.
  # "ISO/IEC", claimed by both ISO and IEC) return several flavors.
  #
  #   Relaton.prefix_flavor("NIST")    # => [Relaton::Nist]
  #   Relaton.prefix_flavor("ISO/IEC") # => [Relaton::Iec, Relaton::Iso]
  #   Relaton.prefix_flavor("BOGUS")   # => []
  #
  # NOTE: each flavor is a lazy namespace module (Relaton::LazyFlavor): using
  # a constant or module method of it loads the flavor's file. To resolve a
  # prefix without loading flavor code, use
  # `Relaton::Db::Registry.instance.processors_by_prefix(prefix)`.
  #
  # @param prefix [String]
  # @return [Array<Module>]
  def self.prefix_flavor(prefix)
    Db::Registry.instance.flavors_by_prefix(prefix)
  end

  # SDO organization & logo store (metanorma#346, relaton-db#132). Looks up a
  # standards body by abbreviation and returns its metadata — names/translations
  # and logo variants — from the `relaton-data-sdo` data repo. This is a
  # non-flavor store: no processor, no Db::Registry entry.
  #
  #   org = Relaton.organization("ISO")
  #   org.name                                   # default name
  #   org.name("fr")                             # translated name
  #   org.name(language: "fr")                   # translated name (keyword form)
  #   org.logo_query(format: "eps", style: "default")  # matching logo variants
  #   org.logo(format: "eps", style: "default")        # one logo
  #
  # @param abbreviation [String]
  # @return [Relaton::Sdo::Organization, nil]
  def self.organization(abbreviation)
    Sdo::Store.instance.organization(abbreviation)
  end

  # Load the flavor code this process will use **in the main Ractor**, before
  # any worker Ractor spawns (docs/ractor.md, "Before you spawn a worker").
  #
  # Flavor code is loaded lazily — each processor requires its flavor inside
  # `get`/`from_xml`/`from_yaml`/`grammar_hash`/`remove_index_file` — and a
  # non-main Ractor must not be the one to run that `require`: Ruby lets the
  # file load, but the objects it creates belong to the worker that required
  # it, so the worker raises `Ractor::IsolationError` on the first constant it
  # reads back and the flavor's autoload is spent for the whole process. Main
  # Ractor *loading* does not propagate to workers, exactly as main-Ractor
  # configuration does not (that channel is `Context.seal` / `.adopt`).
  #
  #   Relaton.prepare!                        # every registered flavor
  #   Relaton.prepare!(:iso, :iec)            # only the flavors it will use
  #   snapshot = Relaton::Context.seal        # configuration, the other half
  #   Ractor.new(snapshot) do |sealed|
  #     Relaton::Context.adopt(sealed)
  #     Relaton::Db.new(nil, nil).fetch("ISO 9001", nil, {})
  #   end
  #
  # What it loads per flavor is the flavor's own declaration
  # (`Core::Processor#runtime_requires`), plus every autoload the prepared
  # namespaces still hold — an autoload is a require, with the same rule.
  # `pubid` is loaded too: every cache key parses through it. Flavors the
  # caller did not name are left exactly as they were, so `prepare!(:iso)` does
  # not load the other forty-two.
  #
  # Naming flavors prepares the fetch path: those flavors, the shared
  # components the fetch reads (`SHARED_COMPONENTS`), and any other component
  # this process has already loaded. With no argument every flavor and every
  # component is prepared.
  #
  # @param flavors [Array<Symbol, String>] a flavor name as the gem path's
  #   last segment (`:iso`, `"3gpp"`); none means every registered flavor
  # @return [Array<Symbol>] the processors that were prepared
  # @raise [ArgumentError] an unknown flavor name
  def self.prepare!(*flavors)
    require "pubid"

    segment = ->(processor) { processor.short.to_s.sub(/\Arelaton_/, "") }
    names = flavors.map(&:to_s)
    processors = Db::Registry.instance.processors.values
    prepared = processors.select { |processor| names.empty? || names.include?(segment.call(processor)) }
    unknown = names - processors.map(&segment)
    raise ArgumentError, "unknown flavor #{unknown.join(', ')}" unless unknown.empty?

    prepared.flat_map(&:runtime_requires).uniq.each { |path| require path }
    load_autoloads(names.empty? ? :all : prepared.map { |processor| processor.class.name.split("::")[1].to_sym })
    publish_model_state
    prepared.map(&:short)
  end

  # Publish every loaded lutaml model's global read-only state from the main
  # Ractor (docs/ractor.md). lutaml-model compiles that state — the state-seed
  # and content-scanner methods, the XML transform's rule records — on the
  # model class the first time it transforms; Ruby 4.1 refuses the class
  # modification from a non-main Ractor ("can not modify ... because it is
  # created by another Ractor", relaton#940), and a model first transformed
  # in a worker therefore raised. `publish_ractor_state!` is lutaml-model's
  # own entry point for compiling it in main; it is idempotent.
  #
  # Only loaded classes are published: a pending autoload belongs to a flavor
  # the caller did not prepare, and forcing it here would be the load this
  # method exists to keep out of workers. A model that no class in scope
  # reaches is left to the worker's own context (Lutaml::Model::RactorContext).
  #
  # @return [Integer] the number of model classes published
  def self.publish_model_state
    return 0 unless defined?(::Lutaml::Model::Serialize)

    seen = {}
    published = 0
    walk = lambda do |mod|
      next if seen[mod.object_id]

      seen[mod.object_id] = true
      mod.constants(false).each do |name|
        next if mod.autoload?(name)

        value = mod.const_get(name, false)
        next unless value.is_a?(Module) && value.name.to_s.start_with?("Relaton")

        if value.is_a?(Class) && value.include?(::Lutaml::Model::Serialize)
          value.publish_ractor_state!
          published += 1
        end

        walk.call(value)
      end
    end
    walk.call(Relaton)
    published
  end

  # The shared components every fetch reads whichever flavor it routes to.
  SHARED_COMPONENTS = %i[Bib Index Core Db Logger Equivalence Json Store
                         Profile Diagnostics Log].freeze

  # Force, in the main Ractor, the pending autoloads of +scope+ — the prepared
  # flavors' own modules (several load their model through autoloads rather
  # than `require_relative`), the shared components, and any namespace this
  # process already loaded. A component the caller did not touch is left
  # alone: `prepare!(:iso)` does not load the org vocabulary or the profile
  # models. An autoload that fires in a worker is a require in a worker (see
  # {.prepare!}).
  #
  # @param scope [Symbol, Array<Symbol>] :all, or the top-level namespace
  #   names to force (plus {SHARED_COMPONENTS} and what is already loaded)
  # @return [void]
  def self.load_autoloads(scope)
    seen = {}

    walk = lambda do |mod|
      next if seen[mod.object_id]

      seen[mod.object_id] = true
      forced = []
      mod.constants(false).each do |name|
        path = mod.autoload?(name)
        lazy_path = if path.nil? && mod.equal?(Relaton) &&
                       mod.const_defined?(name, false)
                      LazyFlavor.path mod.const_get(name, false)
                    end
        next if (path || lazy_path) &&
          !autoload_in_scope?(mod, name, path, scope)

        forced << name
        require path if path
        require lazy_path if lazy_path
      end
      forced.each do |name|
        value = mod.const_get(name, false)
        walk.call(value) if value.is_a?(Module) && value.name.to_s.start_with?("Relaton")
      end
    end
    walk.call(Relaton)
  end

  # Whether a pending autoload or a lazy flavor module is in the scope
  # {.prepare!} was given: a top-level entry is in scope when everything is
  # asked for, when it names a shared component, or when it is one of the
  # prepared flavors; anything nested inside a namespace the walk already
  # entered is in scope.
  #
  # @return [Boolean]
  def self.autoload_in_scope?(mod, name, _path, scope)
    return true if scope == :all
    return true unless mod.equal?(Relaton)

    SHARED_COMPONENTS.include?(name) || scope.include?(name)
  end
end

require_relative "relaton/db"
