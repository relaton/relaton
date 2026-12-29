# frozen_string_literal: true

require_relative "../shareable"

module Relaton
  module Diagnostics
    # The default diagnostic sink: writes each Precono::Diagnostic through
    # the existing Relaton logger pool, whose :default logger writes to
    # stderr at warn and above, so migrating a warning to a diagnostic does
    # not change what the user sees by default.
    module LegacySink
      LEVELS = Relaton::Shareable.deep_freeze(
        "error" => :error,
        "warning" => :warn,
        "info" => :info,
        "hint" => :info,
      )

      def self.write(diagnostic)
        level = LEVELS.fetch(diagnostic.severity, :warn)
        Relaton.logger_pool.public_send(level, diagnostic.message,
                                        progname(diagnostic))
      end

      # The flavor's legacy progname ("relaton-iso", ...), when the
      # diagnostic carries the relaton.flavor extension.
      def self.progname(diagnostic)
        flavor = diagnostic.metadata&.fetch("relaton.flavor", nil)
        flavor ? "relaton-#{flavor}" : "relaton"
      end
    end
  end
end
