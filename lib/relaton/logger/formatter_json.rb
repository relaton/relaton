require "json"
module Relaton::Logger
  class FormatterJSON < ::Logger::Formatter
    def call(severity, _datetime, progname, msg, **args)
      hash = { prog: progname, message: msg, severity: severity }.merge(args)
      JSON.generate(hash) + "\n"
    end
  end
end
