module Relaton
  module Bsh
    # Structured BSH document identifier, backed by `Pubid::Bsh`.
    #
    # Parses its `content` into a `Pubid::Bsh::Identifier` kept in `@pubid`,
    # while the lutaml `content` attribute stays a plain string for
    # serialization. Parsing is soft: a missing pubid gem or non-BSH content
    # leaves `@pubid` nil rather than raising during deserialization.
    class Docidentifier < Bib::Docidentifier
      attr_reader :pubid

      def initialize(attrs = {}, options = {})
        pubid = attrs.is_a?(Hash) ? attrs.delete(:pubid) : nil
        attrs[:content] ||= pubid.to_s if pubid
        super
        @pubid = pubid if pubid
      end

      def content=(value)
        super
        return unless value

        @pubid = begin
          require "pubid"
          ::Pubid::Bsh::Identifier.parse(value)
        rescue LoadError, StandardError
          nil
        end
      end
    end
  end
end
