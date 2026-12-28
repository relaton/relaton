# frozen_string_literal: true

require "moxml"

module Relaton
  module Core
    # XPath path results are document-ordered by definition, but Moxml's
    # leptris adapter returns some node-sets reversed (moxml 0.6.64/0.6.66:
    # `//a[@class="c"]`, and `.//a[@href]` on those pages, come back last
    # match first), so `at_xpath` answers the last match for the first and
    # `email, org = node.xpath(".//a[@href]")` misassigns. Normalize every
    # Node#xpath/#at_xpath; Moxml::Document defines its own pair and is
    # prepended separately. Scalars (count(), string(), boolean()) pass
    # through untouched.
    module MoxmlDocumentOrder
      def xpath(expression, namespaces = nil)
        result = super
        result.respond_to?(:document_order) ? result.document_order : result
      end

      def at_xpath(expression, namespaces = nil)
        result = xpath(expression, namespaces)
        # A root's parent is a document, whose #first returns the root again.
        result.is_a?(Moxml::NodeSet) ? result.first : result
      end
    end
  end
end

Moxml::Node # autoloads moxml/node, which defines Moxml::NodeBehavior
Moxml::NodeBehavior.prepend(Relaton::Core::MoxmlDocumentOrder)
Moxml::Document.prepend(Relaton::Core::MoxmlDocumentOrder)
