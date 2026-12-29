# frozen_string_literal: true

require "precono"
require_relative "setting"

module Relaton
  module Log
    # Per-Ractor channel configuration for the declared relaton.* channels:
    # the minimum level emitted on a channel and the sink its events go to.
    # Defaults: the channel's declared level and NullHandler (silent).
    class Configuration
      def initialize
        @levels = {}
        @sinks = {}
      end

      # A settable view of one declared channel:
      #
      #   config.channel("relaton.parse").level = "debug"
      #   config.channel("relaton.parse").sink = sink
      #
      # @return [Relaton::Log::Setting]
      def channel(name)
        Setting.new(self, Log.channel_declaration(name).name)
      end

      # @return [String] the minimum level emitted on +name+
      def level_for(name)
        declaration = Log.channel_declaration(name)
        @levels.fetch(declaration.name) { declaration.level }
      end

      # @return [Object] the sink receiving +name+'s LogEvents
      def sink_for(name)
        declaration = Log.channel_declaration(name)
        @sinks.fetch(declaration.name) { NullHandler }
      end

      def set_level(name, level)
        declaration = Log.channel_declaration(name)
        @levels[declaration.name] = validate_level(level)
      end

      def set_sink(name, sink)
        declaration = Log.channel_declaration(name)
        unless sink.respond_to?(:write)
          raise ArgumentError, "sink must respond to #write"
        end

        @sinks[declaration.name] = sink
      end

      private

      def validate_level(level)
        value = level.to_s
        return value if Precono::LEVELS.include?(value)

        raise ArgumentError, "unknown relaton channel level: #{level.inspect}"
      end
    end
  end
end
