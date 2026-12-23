require_relative "../context"

module Relaton::Logger
  module Config
    def configure
      yield configuration if block_given?
    end

    # This Ractor's configuration (Relaton::Context): the logger pool holds
    # IO objects, so it is never sealed into a worker — every Ractor builds
    # its own.
    def configuration
      Relaton::Context.current.fetch(:logger_configuration) { self::Configuration.new }
    end

    # Drop the configuration; the next access builds the default pool
    # (the spec seam).
    def reset_configuration!
      Relaton::Context.current.reset(:logger_configuration)
    end
  end

  class Configuration
    # @return [Array<Relaton::Logger::Log>] List of loggers
    attr_reader :logger_pool

    def initialize
      @logger_pool ||= Pool.new
      @logger_pool[:default] = Log.new($stderr, levels: default_levels)
    end

    #
    # Replace the current list of loggers with the given list of loggers.
    #
    # @param [Array<Relaton::Logger::Log>] loggers list of loggers
    #
    # @return [void]
    #
    def logger_pool=(loggers)
      @logger_pool.loggers = loggers
    end

    private

    def default_levels
      (default_threshold..::Logger::FATAL).to_a
    end

    def default_threshold
      [::Logger::Severity.coerce(ENV.fetch("RELATON_LOG_LEVEL", "warn")), ::Logger::FATAL].min
    rescue ArgumentError
      ::Logger::WARN
    end
  end

  extend Config
end
