# frozen_string_literal: true

require "relaton"

# A real channel sink: records every Precono::LogEvent it receives.
class PreconoSpecSink
  attr_reader :events

  def initialize
    @events = []
  end

  def write(event)
    @events << event
  end
end

RSpec.describe "Precono relaton profile" do
  def shareable?(value)
    defined?(Ractor) ? Ractor.shareable?(value) : value.frozen?
  end

  def ractor_result(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  before do
    Relaton::Diagnostics.reset!
    Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
  end

  after do
    Relaton::Diagnostics.reset!
    Relaton::Log.reset_configuration!
  end

  describe "profile" do
    it "is valid against the Precono profile metaschema and namespace lint" do
      expect(Precono.validate_profile(Relaton.precono_profile)).to be_empty
    end

    it "declares the relaton source, code prefix and codes" do
      profile = Relaton.precono_profile
      expect(profile["profile"]).to eq "relaton"
      expect(profile["profile_version"]).to eq "0.2.0"
      expect(profile["source"]).to eq "relaton"
      expect(profile["schema_version"]).to eq Precono::SCHEMA_VERSION
      expect(profile["schema_version"]).to eq "0.2.0"
      expect(profile["code_prefixes"]).to eq ["RELATON_"]
      expect(profile["codes"].keys).to contain_exactly(
        "RELATON_PUBID", "RELATON_GB_ISOICS"
      )
      expect(profile["codes"].values.map { |entry| entry["source"] }.uniq).to eq ["relaton"]
    end

    it "declares the relaton.flavor JSON-LD context fragment (schema 0.2)" do
      expect(Relaton.precono_profile["context"]).to eq(
        "relaton.flavor" => "https://precono.org/ns/relaton#flavor"
      )
    end

    it "is frozen and shareable" do
      expect(Relaton.precono_profile).to be_frozen
      expect(shareable?(Relaton.precono_profile)).to be true
    end

    it "registers the relaton.flavor extension and validates diagnostics with a registry" do
      diagnostic = Relaton::Diagnostics.pubid_parse_failed("X 1", flavor: "iso")
      violations = Precono.validate_with_registry(
        "diagnostic", diagnostic.to_h, [Relaton.precono_profile]
      )
      expect(violations).to be_empty
    end

    it "rejects an undeclared metadata extension" do
      diagnostic = Precono::Diagnostic.new(
        code: "RELATON_PUBID", severity: "warning", message: "x",
        source: "relaton", metadata: { "relaton.unknown" => "y" }
      )
      violations = Precono.validate_with_registry(
        "diagnostic", diagnostic.to_h, [Relaton.precono_profile]
      )
      expect(violations.map { |v| [v.pointer, v.keyword] }).to include(
        ["/metadata/relaton.unknown", "undeclared_extension"]
      )
    end
  end

  describe "channels" do
    it "declares the relaton.* channels as Precono::Channel values" do
      channels = Relaton.precono_channels
      expect(Relaton.log_channels).to equal channels
      expect(channels).to all(be_a(Precono::Channel))
      expect(channels.map(&:name)).to eq %w[relaton.parse relaton.fetch relaton.scrape]
      expect(channels.map(&:source).uniq).to eq ["relaton"]
      expect(channels.map(&:level).uniq).to eq ["info"]
      channels.each do |channel|
        expect(Precono.validate("channel", channel.to_h)).to be_empty
      end
    end

    it "is frozen and shareable" do
      channels = Relaton.precono_channels
      expect(channels).to be_frozen
      expect(channels).to all(be_frozen)
      expect(shareable?(channels)).to be true
    end
  end

  describe "channel logger" do
    it "defaults to the declared level and the NullHandler sink" do
      logger = Relaton::Log.channel("relaton.parse")
      expect(logger).to be_a Relaton::Log::ChannelLogger
      expect(logger.channel).to eq Relaton.precono_channels.find { |c| c.name == "relaton.parse" }
      expect(logger.level).to eq "info"
      expect(logger.sink).to equal Relaton::Log::NullHandler
      expect(logger.enabled?("debug")).to be false
      expect(logger.enabled?("warn")).to be true
    end

    it "writes LogEvents to a configured sink and filters below the level" do
      sink = PreconoSpecSink.new
      Relaton::Log.configure do |config|
        expect(config.channel("relaton.parse").level).to eq "info"
        config.channel("relaton.parse").level = "debug"
        config.channel("relaton.parse").sink = sink
      end

      logger = Relaton::Log.channel("relaton.parse")
      expect(logger.level).to eq "debug"
      event = logger.debug("parsing", attributes: { "relaton.flavor" => "iso" })
      expect(sink.events).to eq [event]
      expect(event).to be_a Precono::LogEvent
      expect(event.channel).to eq "relaton.parse"
      expect(event.level).to eq "debug"
      expect(event.message).to eq "parsing"
      expect(event.attributes).to eq("relaton.flavor" => "iso")
      expect(event).to be_frozen
      expect(shareable?(event)).to be true
    end

    it "drops events below the configured level" do
      sink = PreconoSpecSink.new
      Relaton::Log.configure { |config| config.channel("relaton.fetch").sink = sink }
      logger = Relaton::Log.channel("relaton.fetch")
      expect(logger.debug("fetching")).to be_nil
      expect(sink.events).to be_empty
    end

    it "can route channel events to the existing logger pool" do
      Relaton::Log.configure do |config|
        config.channel("relaton.fetch").level = "warn"
        config.channel("relaton.fetch").sink = Relaton::Log::LoggerSink
      end
      logger = Relaton::Log.channel("relaton.fetch")
      expect { logger.warn("fetch warning") }
        .to output(/\[relaton\] WARN: fetch warning/).to_stderr_from_any_process
    end

    it "rejects unknown channels, levels and sinks" do
      expect { Relaton::Log.channel("relaton.unknown") }
        .to raise_error(ArgumentError, /unknown relaton channel/)
      expect { Relaton::Log.configure { |c| c.channel("relaton.parse").level = "loud" } }
        .to raise_error(ArgumentError, /unknown relaton channel level/)
      expect { Relaton::Log.configure { |c| c.channel("relaton.parse").sink = Object.new } }
        .to raise_error(ArgumentError, /respond to #write/)
    end
  end

  describe "diagnostics" do
    it "emits a frozen, shareable Precono::Diagnostic and records it" do
      diagnostic = Relaton::Diagnostics.emit(
        code: "RELATON_PUBID", severity: "warning",
        message: "Failed to parse Pubid: X 1",
        metadata: { "relaton.flavor" => "iso" }
      )
      expect(diagnostic).to be_a Precono::Diagnostic
      expect(diagnostic.code).to eq "RELATON_PUBID"
      expect(diagnostic.severity).to eq "warning"
      expect(diagnostic.source).to eq "relaton"
      expect(diagnostic.message).to eq "Failed to parse Pubid: X 1"
      expect(diagnostic).to be_frozen
      expect(shareable?(diagnostic)).to be true
      expect(Relaton::Diagnostics.diagnostics).to eq [diagnostic]
    end

    it "carries a schema 0.2 Location (artifact, range, pointer) through emit" do
      location = Precono::Location.new(
        artifact: "file:///sources/iso-9001.adoc",
        range: { start: { line: 42, column: 3 }, end: { line: 42, column: 40 } },
        pointer: "clause-5",
        pointer_scheme: "element-id"
      )
      diagnostic = Relaton::Diagnostics.emit(
        code: "RELATON_PUBID", severity: "warning",
        message: "Failed to parse Pubid: X 1",
        metadata: { "relaton.flavor" => "iso" },
        location: location
      )
      expect(diagnostic.location).to eq location
      expect(diagnostic.location.artifact).to eq "file:///sources/iso-9001.adoc"
      expect(diagnostic.location.pointer).to eq "clause-5"
      expect(diagnostic.location.pointer_scheme).to eq "element-id"
      expect(diagnostic.location.range.start.line).to eq 42
      expect(diagnostic.location.range.end.column).to eq 40
      expect(Precono.validate_with_registry(
        "diagnostic", diagnostic.to_h, [Relaton.precono_profile]
      )).to be_empty
      expect(diagnostic).to be_frozen
      expect(shareable?(diagnostic)).to be true
    end

    it "collects the diagnostics emitted by a block and restores the outer collector" do
      diagnostics = Relaton::Diagnostics.collect do
        Relaton::Diagnostics.gb_isoics_not_found("L80")
        Relaton::Diagnostics.pubid_parse_failed("X 1", flavor: "iso")
      end
      expect(diagnostics.map(&:code)).to eq %w[RELATON_GB_ISOICS RELATON_PUBID]
      expect(diagnostics.map(&:message)).to eq [
        'code "L80" not found in ICS list',
        "Failed to parse Pubid: X 1"
      ]
      expect(diagnostics.map(&:metadata)).to eq [
        { "relaton.flavor" => "gb" }, { "relaton.flavor" => "iso" }
      ]
      expect(Relaton::Diagnostics.diagnostics).to be_empty
    end

    it "exposes and drains the recorded diagnostics" do
      Relaton::Diagnostics.gb_isoics_not_found("L80")
      expect(Relaton::Diagnostics.diagnostics.map(&:code)).to eq ["RELATON_GB_ISOICS"]
      expect(Relaton::Diagnostics.drain.map(&:code)).to eq ["RELATON_GB_ISOICS"]
      expect(Relaton::Diagnostics.diagnostics).to be_empty
    end

    it "writes through the default sink to the existing logger pool" do
      Relaton::Diagnostics.reset!
      expect { Relaton::Diagnostics.pubid_parse_failed("BAD", flavor: "iso") }
        .to output("[relaton-iso] WARN: Failed to parse Pubid: BAD\n")
        .to_stderr_from_any_process
    end

    it "silences the stderr output with the NullSink" do
      Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
      expect { Relaton::Diagnostics.pubid_parse_failed("BAD", flavor: "iso") }
        .not_to output.to_stderr
    end

    it "resets the sink back to the LegacySink default" do
      Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
      expect(Relaton::Diagnostics.sink).to equal Relaton::Diagnostics::NullSink
      Relaton::Diagnostics.reset!
      expect(Relaton::Diagnostics.sink).to equal Relaton::Diagnostics::LegacySink
    end
  end

  describe "Ractor safety", if: RUBY_ENGINE == "ruby" && defined?(Ractor) &&
                                !(/mingw|mswin|windows/.match?(Gem::Platform.local.os) || false) do
    it "materialises a per-Ractor channel logger from the frozen channel config" do
      channels = Relaton.precono_channels
      ractor = Ractor.new(channels) do |shared|
        logger = Relaton::Log.channel("relaton.parse")
        event = logger.info("in worker")
        [shared.size, logger.class.name, event.channel, event.level]
      end
      expect(ractor_result(ractor)).to eq(
        [3, "Relaton::Log::ChannelLogger", "relaton.parse", "info"]
      )
    end

    it "records diagnostics in the worker without sharing the collector" do
      Relaton::Diagnostics.reset!
      ractor = Ractor.new do
        Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
        reload = Relaton::Diagnostics.gb_isoics_not_found("L80")
        [reload.code, Relaton::Diagnostics.diagnostics.size]
      end
      expect(ractor_result(ractor)).to eq ["RELATON_GB_ISOICS", 1]
      expect(Relaton::Diagnostics.diagnostics).to be_empty
    end
  end
end
