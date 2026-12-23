# frozen_string_literal: true

require "relaton"

RSpec.describe Relaton::Context do
  # The suite shares the process context with every other example: each
  # probe slot is unique to this file and dropped afterwards.
  PROBE = :context_spec_probe

  after do
    described_class.current.reset(PROBE)
    Relaton::Db.reset_configuration!
    Relaton::Index.reset_configuration!
    Relaton::Index.reset_pool!
    Relaton::Sdo.reset_configuration!
    Relaton::Logger.reset_configuration!
  end

  it "memoizes the slot on first fetch" do
    described_class.current.reset(PROBE)
    first = described_class.current.fetch(PROBE) { %w[once] }
    second = described_class.current.fetch(PROBE) { raise "rebuilt the slot" }

    expect(second).to equal(first)
  end

  it "replaces the slot on set and rebuilds it after reset" do
    described_class.current.reset(PROBE)
    described_class.current.set(PROBE, :installed)

    expect(described_class.current.fetch(PROBE) { :built }).to eq :installed

    described_class.current.reset(PROBE)

    expect(described_class.current.fetch(PROBE) { :built }).to eq :built
  end

  describe ".seal" do
    it "publishes only the sealable configuration slots" do
      Relaton::Db.configuration
      Relaton::Index.config
      Relaton::Sdo.configuration
      Relaton::Logger.configuration
      described_class.current.set(PROBE, Object.new)

      expect(described_class.seal.keys).to contain_exactly(
        :db_configuration, :index_config, :sdo_configuration
      )
    end

    it "publishes a shareable snapshot" do
      skip "Ractor is required" unless defined?(Ractor)

      expect(Ractor.shareable?(described_class.seal)).to be true
    end

    it "publishes the current values without touching the live configuration" do
      Relaton::Db.configure do |c|
        c.api_timeout = 11
        c.api_host = +"https://example.test"
      end

      snapshot = described_class.seal

      expect(snapshot[:db_configuration][:class]).to eq Relaton::Db::Configuration
      expect(snapshot[:db_configuration][:values]).to include(api_timeout: 11)
      expect(Relaton::Db.configuration).not_to be_frozen
      expect(Relaton::Db.configuration.api_host).not_to be_frozen
      expect(Relaton::Db.configuration.api_host).to eq "https://example.test"
    end

    it "refuses an attribute that is not a plain value" do
      Relaton::Index.configure { |c| c.storage = Object.new }

      expect { described_class.seal }.to raise_error(
        Relaton::Context::Unsealable, /index_config\.storage/
      )
    end
  end

  describe ".adopt" do
    it "refuses a snapshot that is not sealed" do
      expect { described_class.adopt(db_configuration: Object.new) }
        .to raise_error(ArgumentError, /Context\.seal/)
    end

    it "rebuilds the configuration as this Ractor's own, mutable" do
      Relaton::Db.configure { |c| c.api_timeout = 12 }
      snapshot = described_class.seal
      snapshot.freeze unless defined?(Ractor)
      Relaton::Db.reset_configuration!

      described_class.adopt(snapshot)

      expect(Relaton::Db.configuration.api_timeout).to eq 12
      Relaton::Db.configure { |c| c.api_timeout = 34 }
      expect(Relaton::Db.configuration.api_timeout).to eq 34
      expect(snapshot[:db_configuration][:values][:api_timeout]).to eq 12
      expect(Relaton::Db.configuration).not_to be_frozen
    end
  end
end
