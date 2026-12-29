# frozen_string_literal: true

require "precono"
require "time"
require_relative "../shareable"

module Relaton
  module Log
    # A per-Ractor logger for one declared channel: filters events below the
    # configured minimum level and builds Precono::LogEvent values for the
    # configured sink. Logger-compatible (trace/debug/info/warn/error/fatal).
    class ChannelLogger
      LEVEL_INDEX = Relaton::Shareable.deep_freeze(
        Precono::LEVELS.each_with_index.to_h,
      )

      # @return [Precono::Channel] the declared channel
      attr_reader :channel

      # @return [String] the minimum emitted level
      attr_reader :level

      # @return [Object] receives each LogEvent via #write
      attr_reader :sink

      # @param channel [Precono::Channel] the declared channel
      # @param level [String, nil] minimum emitted level (defaults to the
      #   channel's declared level)
      # @param sink [Object, nil] receives each LogEvent via #write
      def initialize(channel, level: nil, sink: nil)
        @channel = channel
        @level = (level || channel.level).to_s
        unless LEVEL_INDEX.key?(@level)
          raise ArgumentError,
                "unknown relaton channel level: #{@level.inspect}"
        end

        @sink = sink || NullHandler
      end

      # Whether an event at +level+ is emitted.
      def enabled?(level)
        LEVEL_INDEX.fetch(level.to_s) >= LEVEL_INDEX.fetch(@level)
      end

      # Emit a Precono::LogEvent on this channel.
      #
      # @param level [String, Symbol] trace..fatal
      # @param message [String, nil]
      # @param attributes [Hash, nil] event attributes
      # @param correlation_id [String, nil]
      # @return [Precono::LogEvent, nil] nil when the level is filtered
      def log(level, message = nil, attributes: nil, correlation_id: nil)
        level = level.to_s
        unless LEVEL_INDEX.key?(level)
          raise ArgumentError, "unknown relaton channel level: #{level.inspect}"
        end
        return nil unless enabled?(level)

        message = yield if message.nil? && block_given?
        event = Precono::LogEvent.new(
          timestamp: Time.now.utc.iso8601,
          channel: @channel.name,
          level: level,
          message: message,
          attributes: attributes,
          correlation_id: correlation_id,
        )
        @sink.write(event)
        event
      end

      # Explicit methods, not define_method: a block-backed method carries
      # a Proc created in the defining Ractor and a worker Ractor calling
      # it raises "defined with an un-shareable Proc in a different Ractor".
      def trace(message = nil, **opts, &block)
        log("trace", message, **opts, &block)
      end

      def debug(message = nil, **opts, &block)
        log("debug", message, **opts, &block)
      end

      def info(message = nil, **opts, &block)
        log("info", message, **opts, &block)
      end

      def warn(message = nil, **opts, &block)
        log("warn", message, **opts, &block)
      end

      def error(message = nil, **opts, &block)
        log("error", message, **opts, &block)
      end

      def fatal(message = nil, **opts, &block)
        log("fatal", message, **opts, &block)
      end
    end
  end
end
