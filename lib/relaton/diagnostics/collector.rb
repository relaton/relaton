# frozen_string_literal: true

module Relaton
  module Diagnostics
    # This Ractor's ordered collection of Precono::Diagnostic values. One
    # per Ractor's Context; its threads share it, so appends are locked.
    class Collector
      def initialize
        @items = []
        @mutex = Mutex.new
      end

      # @param diagnostic [Precono::Diagnostic]
      # @return [Precono::Diagnostic]
      def add(diagnostic)
        @mutex.synchronize { @items << diagnostic }
        diagnostic
      end

      # @return [Array<Precono::Diagnostic>] a frozen snapshot
      def to_a
        @mutex.synchronize { @items.dup.freeze }
      end

      def clear
        @mutex.synchronize { @items.clear }
        nil
      end

      def size
        @mutex.synchronize { @items.size }
      end
    end
  end
end
