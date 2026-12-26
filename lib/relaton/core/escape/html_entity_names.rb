# frozen_string_literal: true

require "lutaml/xml"
require_relative "../escape"
require_relative "../../shareable"

module Relaton
  module Core
    module Escape
      HTML_ENTITY_NAME = /&([a-zA-Z][a-zA-Z0-9]*);/
      HTML_ONLY_CODEPOINTS = Relaton::Shareable.deep_freeze(
        Lutaml::Xml::HtmlEntities::NAMED_TO_CODEPOINT.except(*HTML_UNESCAPES.keys),
      )

      # Decodes HTML entity names (`&trade;`) in marked-up text. The five XML
      # entities, numeric references and unknown names stay as written.
      #
      # @param markup [String, nil]
      # @return [String]
      def decode_html_entity_names(markup)
        markup.to_s.gsub(HTML_ENTITY_NAME) do |entity|
          codepoint = HTML_ONLY_CODEPOINTS[$1]
          codepoint ? [codepoint].pack("U") : entity
        end
      end
    end
  end
end
