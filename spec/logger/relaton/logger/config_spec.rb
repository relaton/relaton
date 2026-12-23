describe Relaton::Logger::Config do
  it "configure" do
    Relaton::Logger.configure do |conf|
      conf.logger_pool[:default] = :logger_1
      conf.logger_pool[:logger2] = :logger_2
    end
    expect(Relaton::Logger.configuration.logger_pool.loggers).to eq default: :logger_1, logger2: :logger_2
  end

  it "logger_pool=" do
    Relaton::Logger.configuration.logger_pool = { default: :logger_1, logger2: :logger_2 }
    expect(Relaton::Logger.configuration.logger_pool.loggers).to eq default: :logger_1, logger2: :logger_2
  end
end

describe Relaton::Logger::Configuration do
  let(:screen) { StringIO.new }

  around do |example|
    saved_level = ENV.delete("RELATON_LOG_LEVEL")
    saved_stderr = $stderr
    $stderr = screen
    example.run
  ensure
    $stderr = saved_stderr
    saved_level ? ENV["RELATON_LOG_LEVEL"] = saved_level : ENV.delete("RELATON_LOG_LEVEL")
  end

  def default_levels
    described_class.new.logger_pool[:default].levels
  end

  it "keeps info messages off the default logger" do
    expect(default_levels).to eq Set[Logger::WARN, Logger::ERROR, Logger::FATAL]
  end

  it "writes warnings but not info messages to the default IO" do
    pool = described_class.new.logger_pool
    pool.info "fetch info"
    expect(screen.string).to be_empty
    pool.warn "fetch warning"
    expect(screen.string).to include "WARN: fetch warning"
  end

  it "gives info messages to a logger that asks for them" do
    pool = described_class.new.logger_pool
    file = StringIO.new
    pool[:file] = Relaton::Logger::Log.new(file, levels: %i[info warn])
    pool.info "fetch info"
    expect(file.string).to include "INFO: fetch info"
    expect(screen.string).to be_empty
  end

  it "puts info back with RELATON_LOG_LEVEL=info" do
    ENV["RELATON_LOG_LEVEL"] = "info"
    expect(default_levels).to eq Set[Logger::INFO, Logger::WARN, Logger::ERROR, Logger::FATAL]
  end

  it "adds debug with RELATON_LOG_LEVEL=DEBUG" do
    ENV["RELATON_LOG_LEVEL"] = "DEBUG"
    expect(default_levels).to include Logger::DEBUG, Logger::INFO
  end

  it "shows errors only with RELATON_LOG_LEVEL=error" do
    ENV["RELATON_LOG_LEVEL"] = "error"
    expect(default_levels).to eq Set[Logger::ERROR, Logger::FATAL]
  end

  it "keeps fatal with RELATON_LOG_LEVEL=unknown" do
    ENV["RELATON_LOG_LEVEL"] = "unknown"
    expect(default_levels).to eq Set[Logger::FATAL]
  end

  it "ignores an unknown RELATON_LOG_LEVEL" do
    ENV["RELATON_LOG_LEVEL"] = "loud"
    expect(default_levels).to eq Set[Logger::WARN, Logger::ERROR, Logger::FATAL]
  end
end
