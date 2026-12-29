# frozen_string_literal: true

module Relaton
  module Log
    # A per-channel setting view on a Configuration: `level` and `sink`
    # read and write the channel's configuration entry.
    class Setting
      attr_reader :name

      def initialize(configuration, name)
        @configuration = configuration
        @name = name
      end

      def level
        @configuration.level_for(@name)
      end

      def level=(value)
        @configuration.set_level(@name, value)
      end

      def sink
        @configuration.sink_for(@name)
      end

      def sink=(value)
        @configuration.set_sink(@name, value)
      end
    end
  end
end
