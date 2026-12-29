# frozen_string_literal: true

require "precono"
require "time"
require_relative "context"
require_relative "profile"
require_relative "log/null_handler"
require_relative "log/logger_sink"
require_relative "log/setting"
require_relative "log/configuration"
require_relative "log/channel_logger"

module Relaton
  # The Precono channel provider of relaton (relaton#978, metanorma#2078):
  # the declared relaton.* channels are frozen, shareable Precono::Channel
  # values. A host enumerates them (Relaton.precono_channels /
  # Relaton::Log.channels) and configures levels and sinks per Ractor:
  #
  #   Relaton::Log.configure do |config|
  #     config.channel("relaton.parse").level = "debug"
  #     config.channel("relaton.parse").sink = MySink.new
  #   end
  #
  # A channel logger never crosses a Ractor boundary: every Ractor
  # materialises its own from the frozen channel declarations. The default
  # sink is NullHandler, so channels are silent until a host attaches one.
  module Log
    CONFIG_KEY = :relaton_log_configuration

    class << self
      # The declared channels as frozen Precono::Channel values.
      # @return [Array<Precono::Channel>]
      def channels
        Profile::CHANNELS
      end

      # The declared channel with +name+.
      # @return [Precono::Channel]
      # @raise [ArgumentError] the channel is not declared
      def channel_declaration(name)
        channels.find { |channel| channel.name == name.to_s } ||
          raise(ArgumentError, "unknown relaton channel: #{name.inspect}")
      end

      # This Ractor's logger for a declared channel.
      # @return [Relaton::Log::ChannelLogger]
      def channel(name)
        declaration = channel_declaration(name)
        config = configuration
        ChannelLogger.new(
          declaration,
          level: config.level_for(declaration.name),
          sink: config.sink_for(declaration.name),
        )
      end

      # This Ractor's channel configuration (Context-owned).
      # @return [Relaton::Log::Configuration]
      def configuration
        Relaton::Context.current.fetch(CONFIG_KEY) { Configuration.new }
      end

      def configure
        yield configuration if block_given?
        configuration
      end

      # Drop this Ractor's configuration (the spec seam).
      def reset_configuration!
        Relaton::Context.current.reset(CONFIG_KEY)
      end
    end
  end
end
