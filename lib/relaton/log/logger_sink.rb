# frozen_string_literal: true

require_relative "../shareable"

module Relaton
  module Log
    # A channel sink that forwards Precono::LogEvent values to the existing
    # Relaton logger pool (whose :default logger writes to stderr at warn and
    # above). A host can attach it to keep the legacy output of a channel.
    module LoggerSink
      LEVELS = Relaton::Shareable.deep_freeze(
        "trace" => :debug,
        "debug" => :debug,
        "info" => :info,
        "warn" => :warn,
        "error" => :error,
        "fatal" => :fatal,
      )

      def self.write(event)
        level = LEVELS.fetch(event.level, :info)
        Relaton.logger_pool.public_send(level, event.message, "relaton")
      end
    end
  end
end
