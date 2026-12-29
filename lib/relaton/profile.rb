# frozen_string_literal: true

require "precono"
require_relative "shareable"

module Relaton
  autoload :Log, "relaton/log"

  # The Precono profile fragment for relaton (relaton#978, metanorma#2078,
  # relaton#981): the source value, the relaton.* diagnostic codes, the
  # relaton.flavor extension and its JSON-LD context fragment, and the
  # declared relaton.* channels. This is the frozen, Ractor-shareable view
  # of precono-schema/profiles/relaton.json; the profile is kept valid by
  # Precono.validate_profile in the spec.
  module Profile
    FRAGMENT = Relaton::Shareable.deep_freeze(
      "profile" => "relaton",
      "profile_version" => "0.2.0",
      "schema_version" => Precono::SCHEMA_VERSION,
      "source" => "relaton",
      "description" => "Relaton — bibliographic references to technical " \
                       "standards: identifier parsing, fetching from data " \
                       "sources, and scraping of standards-body web sites.",
      "code_prefixes" => ["RELATON_"],
      "codes" => {
        "RELATON_PUBID" => {
          "source" => "relaton",
          "default_severity" => "warning",
          "summary" => "A document identifier value could not be parsed " \
                       "as a Pubid identifier.",
          "doc_url" => "https://www.precono.org/docs/",
        },
        "RELATON_GB_ISOICS" => {
          "source" => "relaton",
          "default_severity" => "warning",
          "summary" => "A GB CCS code has no entry in the ISO ICS list; " \
                       "its ICS description was not populated.",
          "doc_url" => "https://www.precono.org/docs/",
        },
      },
      "extensions" => {
        "relaton.flavor" => {
          "type" => "string",
          "description" => "Relaton flavor that emitted the diagnostic or " \
                           "event, e.g. iso, gb, iec.",
          "applies_to" => ["Diagnostic", "LogEvent"],
        },
      },
      # JSON-LD context fragment (schema 0.2): gives each namespaced
      # extension attribute an IRI, merged into a message's @context
      # alongside the core context (relaton#981).
      "context" => {
        "relaton.flavor" => "https://precono.org/ns/relaton#flavor",
      },
      "channels" => [
        {
          "name" => "relaton.parse",
          "level" => "info",
          "source" => "relaton",
          "description" => "Parsing of bibliographic identifiers and records.",
        },
        {
          "name" => "relaton.fetch",
          "level" => "info",
          "source" => "relaton",
          "description" => "Fetching of bibliographic records from data " \
                           "sources and caches.",
        },
        {
          "name" => "relaton.scrape",
          "level" => "info",
          "source" => "relaton",
          "description" => "Scraping of standards-body web sites.",
        },
      ],
    )

    # The declared channels as frozen Precono::Channel values, shareable
    # across Ractors.
    CHANNELS = FRAGMENT["channels"].map { |declaration|
      Precono::Channel.from_hash(declaration)
    }.freeze
  end

  class << self
    # The Precono profile fragment relaton declares (relaton#978,
    # metanorma#2078): source "relaton", its diagnostic codes, the
    # relaton.flavor extension and the declared relaton.* channels.
    # Frozen and Ractor-shareable.
    #
    # @return [Hash]
    def precono_profile
      Profile::FRAGMENT
    end

    # The declared relaton.* channels as frozen Precono::Channel values: the
    # channel provider API a host enumerates and configures
    # (Relaton::Log.configure).
    #
    # @return [Array<Precono::Channel>]
    def precono_channels
      Profile::CHANNELS
    end

    # Alias of {.precono_channels}: the channels relaton logs on.
    #
    # @return [Array<Precono::Channel>]
    def log_channels
      Profile::CHANNELS
    end
  end
end
