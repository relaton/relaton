# frozen_string_literal: true

module Relaton
  module Log
    # The default channel sink: discards every LogEvent. Stateless and
    # Ractor-shareable; a host attaches a real sink to receive events.
    module NullHandler
      def self.write(_event)
        nil
      end
    end
  end
end
