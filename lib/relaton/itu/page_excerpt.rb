module Relaton
  module Itu
    # The readable start of a page www.itu.int sent instead of the expected
    # one, for an error message.
    module PageExcerpt
      LENGTH = 200
      EMPTY = "empty page".freeze
      HIDDEN_RE = %r{
        <!--.*?(?:-->|\z) |
        <(script|style)\b.*?(?:</\1\b[^>]*>?|\z)
      }imx
      TAG_RE = /<[^<>]*>/

      # @param body [String, nil] the response body, in any encoding
      # @return [String] tag-free, whitespace-collapsed, valid UTF-8; scripts
      #   and comments are included only when the page has no other text, and a
      #   page without any text is reported as EMPTY
      def self.of(body)
        markup = body.to_s.dup.force_encoding(Encoding::UTF_8).scrub
        text = strip_tags(markup.gsub(HIDDEN_RE, " "))
        text = strip_tags(markup) if text.empty?
        text.empty? ? EMPTY : text[0, LENGTH]
      end

      def self.strip_tags(markup)
        markup.gsub(TAG_RE, " ").gsub(/[[:space:]]+/, " ").strip
      end
      private_class_method :strip_tags
    end
  end
end
