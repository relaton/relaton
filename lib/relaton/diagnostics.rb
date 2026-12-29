# frozen_string_literal: true

require "precono"
require_relative "context"
require_relative "profile"
require_relative "diagnostics/collector"
require_relative "diagnostics/legacy_sink"
require_relative "diagnostics/null_sink"

module Relaton
  # Precono diagnostics (relaton#978, metanorma#2078): warnings and errors
  # are Precono::Diagnostic data reachable through the API, never printed by
  # library code. The per-Ractor collector records them; the configured sink
  # (by default Relaton::Diagnostics::LegacySink, which writes through the
  # existing Relaton logger pool) keeps the previous stderr output.
  #
  #   Relaton::Diagnostics.collect { Relaton::Gb::CCS.new(code: "L80") }
  #   # => [#<data Precono::Diagnostic code="RELATON_GB_ISOICS" ...>]
  #
  #   Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink  # silence
  module Diagnostics
    SOURCE = Profile::FRAGMENT["source"]
    COLLECTOR_KEY = :relaton_diagnostics_collector
    SINK_KEY = :relaton_diagnostics_sink

    class << self
      # The Precono profile fragment relaton declares.
      # @return [Hash]
      def profile
        Profile::FRAGMENT
      end

      # The diagnostics recorded in this Ractor.
      # @return [Array<Precono::Diagnostic>]
      def diagnostics
        collector.to_a
      end

      # The recorded diagnostics, clearing the collector.
      # @return [Array<Precono::Diagnostic>]
      def drain
        items = collector.to_a
        collector.clear
        items
      end

      # Run the block against a fresh collector and answer the diagnostics
      # that were emitted during it; the enclosing collector is restored
      # afterwards.
      #
      # @return [Array<Precono::Diagnostic>]
      def collect
        previous = collector
        scoped = Collector.new
        Relaton::Context.current.set(COLLECTOR_KEY, scoped)
        yield
        scoped.to_a
      ensure
        Relaton::Context.current.set(COLLECTOR_KEY, previous)
      end

      # Drop this Ractor's collector and sink (the spec seam).
      def reset!
        Relaton::Context.current.reset(COLLECTOR_KEY)
        Relaton::Context.current.reset(SINK_KEY)
      end

      # The diagnostic sink of this Ractor (default: LegacySink).
      # @return [Object] responds to #write(diagnostic)
      def sink
        Relaton::Context.current.fetch(SINK_KEY) { LegacySink }
      end

      def sink=(value)
        Relaton::Context.current.set(SINK_KEY, value)
      end

      # Build, record and dispatch a Precono::Diagnostic.
      # @param location [Precono::Location, Hash, nil] schema 0.2 abstract
      #   locator (artifact, range, pointer/pointer_scheme, symbol, context)
      # @return [Precono::Diagnostic]
      def emit(code:, severity:, message:, metadata: nil, notes: nil,
               location: nil, related: nil, correlation_id: nil)
        diagnostic = Precono::Diagnostic.new(
          code: code, severity: severity, message: message, source: SOURCE,
          metadata: metadata, notes: notes, location: location,
          related: related, correlation_id: correlation_id,
        )
        collector.add(diagnostic)
        sink.write(diagnostic)
        diagnostic
      end

      # A document identifier value could not be parsed as its flavor's
      # Pubid identifier: the Precono form of the "Failed to parse Pubid: …"
      # warning (an opt-in replacement for the direct Util.warn call,
      # relaton#978).
      #
      # @param value [String] the identifier content that failed to parse
      # @param flavor [String] the relaton flavor, e.g. "iso"
      # @return [Precono::Diagnostic]
      def pubid_parse_failed(value, flavor:)
        emit(
          code: "RELATON_PUBID",
          severity: "warning",
          message: "Failed to parse Pubid: #{value}",
          metadata: { "relaton.flavor" => flavor },
        )
      end

      # A GB CCS code has no entry in the ISO ICS list: the Precono form of
      # the `[isoics] code "…" not found in ICS list` warning (relaton#977).
      #
      # @param code [String] the GB CCS code
      # @return [Precono::Diagnostic]
      def gb_isoics_not_found(code)
        emit(
          code: "RELATON_GB_ISOICS",
          severity: "warning",
          message: "code \"#{code}\" not found in ICS list",
          metadata: { "relaton.flavor" => "gb" },
        )
      end

      private

      def collector
        Relaton::Context.current.fetch(COLLECTOR_KEY) { Collector.new }
      end
    end
  end
end
