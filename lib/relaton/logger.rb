# frozen_string_literal: true

require "forwardable"
require "logger"

# Ruby's stdlib Logger keeps its severity table (Logger::Severity::LEVELS,
# a private constant) in a plain mutable Hash, which a non-main Ractor
# cannot read — Logger::Severity.coerce then raises Ractor::IsolationError.
# Deep-freeze the table shareable once at load so the stdlib coercion — and
# Relaton::Logger::Log, which rides it — works in any Ractor.
if defined?(::Ractor)
  begin
    levels = ::Logger::Severity.const_get(:LEVELS)
    ::Ractor.make_shareable levels unless ::Ractor.shareable?(levels)
  rescue NameError
    # A logger without the private LEVELS constant: severity coercion is
    # the stdlib's own concern; nothing to share here.
  end
end

require_relative "version"
require_relative "logger/log"
require_relative "logger/log_device"
require_relative "logger/pool"
require_relative "logger/formatter_string"
require_relative "logger/formatter_json"
require_relative "logger/config"
require_relative "logger/channels/gh_issue"

module Relaton
  def self.logger_pool
    Logger.configuration.logger_pool
  end
end
