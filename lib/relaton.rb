# frozen_string_literal: true

# Entry point for the single combined `relaton` gem. Each flavor namespace is
# autoloaded: referencing it (or any nested constant) the first time triggers
# `require "relaton/<flavor>"`, loading that flavor's code on demand rather than
# at `require "relaton"`. When adding a flavor, add an autoload line here.
require_relative "relaton/version"
require_relative "relaton/ractor_support"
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
  autoload :Equivalence, "relaton/equivalence"
  autoload :Core, "relaton/core"
  autoload :Json, "relaton/json"
  autoload :Index, "relaton/index"
  autoload :ApiClient, "relaton/api_client"
  autoload :Store, "relaton/store"
  autoload :Bib, "relaton/bib"
  autoload :ThreeGpp, "relaton/3gpp"
  autoload :Adobe, "relaton/adobe"
  autoload :Ansi, "relaton/ansi"
  autoload :Niso, "relaton/niso"
  autoload :Nema, "relaton/nema"
  autoload :Arxiv, "relaton/arxiv"
  autoload :Bipm, "relaton/bipm"
  autoload :Calconnect, "relaton/calconnect"
  autoload :Ccsds, "relaton/ccsds"
  autoload :Cen, "relaton/cen"
  autoload :Cie, "relaton/cie"
  autoload :Ecma, "relaton/ecma"
  autoload :Etsi, "relaton/etsi"
  autoload :Easc, "relaton/easc"
  autoload :Eu, "relaton/eu"
  autoload :Evs, "relaton/evs"
  autoload :Gost, "relaton/gost"
  autoload :Iana, "relaton/iana"
  autoload :Iala, "relaton/iala"
  autoload :Ieee, "relaton/ieee"
  autoload :Ietf, "relaton/ietf"
  autoload :Iho, "relaton/iho"
  autoload :Isbn, "relaton/isbn"
  autoload :Iso, "relaton/iso"
  autoload :Itu, "relaton/itu"
  autoload :Jcgm, "relaton/jcgm"
  autoload :Nist, "relaton/nist"
  autoload :Oasis, "relaton/oasis"
  autoload :Oiml, "relaton/oiml"
  autoload :Omg, "relaton/omg"
  autoload :Sae, "relaton/sae"
  autoload :Un, "relaton/un"
  autoload :W3c, "relaton/w3c"
  autoload :Xsf, "relaton/xsf"
  autoload :Wmo, "relaton/wmo"
  autoload :Bsi, "relaton/bsi"
  autoload :Bsh, "relaton/bsh"
  autoload :Gb, "relaton/gb"
  autoload :Iec, "relaton/iec"
  autoload :Jis, "relaton/jis"
  autoload :Ogc, "relaton/ogc"
  autoload :Plateau, "relaton/plateau"
  autoload :Doi, "relaton/doi"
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
  # NOTE: returning the flavor module forces that flavor's lazy load. To resolve
  # a prefix without loading flavor code, use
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
end

require_relative "relaton/db"
