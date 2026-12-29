# frozen_string_literal: true

module Relaton
  module Diagnostics
    # A diagnostic sink that discards every diagnostic: a host that consumes
    # only the API sets it to silence the default stderr output.
    module NullSink
      def self.write(_diagnostic)
        nil
      end
    end
  end
end
