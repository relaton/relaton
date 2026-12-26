# frozen_string_literal: true

module Relaton
  module Bib
    # The ordered mixed-content view of a marked-up string. The schema
    # declares a title's content as Basicdoc +BasicElement[0..*]
    # (relaton-models TypedTitleString), and the model stores it as the
    # sanitized markup string that XML (`map_all`) and YAML (`content:`)
    # carry. This class reads that string back as what the schema says it
    # is: the text runs and the inline elements, in document order, through
    # {#nodes}, so a model-only renderer never has to parse markup out of a
    # string (relaton#954 — inline math in a title).
    #
    # Built with lutaml-model's mixed-content mapping over the Sanitizer's
    # element vocabulary; the markup stays the storage, so the XML and YAML
    # forms of every field that exposes this view are unchanged.
    class InlineContent < Lutaml::Model::Serializable
      # The synthetic root the markup is parsed under.
      ROOT = "inline-content"

      # An inline element of the Sanitizer vocabulary. Its attributes are
      # declared per element, its children are kept verbatim as markup in
      # `content`, and the same mixed-content view is available recursively
      # through {#inline_content}.
      class Element < Lutaml::Model::Serializable
        attribute :content, :string

        # The element's children as ordered mixed content.
        #
        # @return [Relaton::Bib::InlineContent]
        def inline_content
          InlineContent.from_markup(content)
        end

        class << self
          # Declare the element's name, its attributes and the verbatim
          # capture of its children.
          def inline_element(name, attributes = {})
            attributes.each { |attr, type| attribute attr, type }

            xml do
              element name
              attributes.each_key { |attr| map_attribute attr, to: attr }
              map_all to: :content
            end
          end
        end
      end

      class Em < Element
        inline_element "em"
      end

      class Strong < Element
        inline_element "strong"
      end

      class Sub < Element
        inline_element "sub"
      end

      class Sup < Element
        inline_element "sup"
      end

      class Tt < Element
        inline_element "tt"
      end

      class Underline < Element
        inline_element "underline"
      end

      class Strike < Element
        inline_element "strike"
      end

      class Smallcap < Element
        inline_element "smallcap"
      end

      class Br < Element
        inline_element "br"
      end

      # A paragraph — a block the Sanitizer admits for abstracts only.
      class P < Element
        inline_element "p"
      end

      # Mathematically formatted text; the notation (Basicdoc StemType) and
      # the verbatim markup of the equation (MathML, AsciiMath or LaTeX).
      class Stem < Element
        inline_element "stem", type: :string, block: :string

        def mathml?
          type.to_s.casecmp("MathML").zero?
        end

        def asciimath?
          type.to_s.casecmp("AsciiMath").zero?
        end

        def latex?
          type.to_s.casecmp("LaTeX").zero?
        end
      end

      class Fn < Element
        inline_element "fn", reference: :string
      end

      class Link < Element
        inline_element "link", target: :string, href: :string
      end

      # A citation of another bibliographic item.
      class Eref < Element
        attribute :target, :string
        attribute :cite_as, :string

        xml do
          element "eref"
          map_attribute "target", to: :target
          map_attribute "cite-as", to: :cite_as
          map_all to: :content
        end
      end

      # A cross-reference to a document element.
      class Xref < Element
        inline_element "xref", target: :string
      end

      # The element name of every inline element this view reads, in the
      # Sanitizer's order, with the attribute it is collected under.
      VOCABULARY = %w[
        em strong sub sup tt underline strike smallcap br stem
        p eref xref fn link
      ].freeze

      attribute :text, :string, collection: true
      VOCABULARY.each do |name|
        attribute name.to_sym, const_get(name.capitalize, false),
                  collection: true
      end

      xml do
        element ROOT
        mixed_content
        map_content to: :text
        VOCABULARY.each { |name| map_element name, to: name.to_sym }
      end

      # Whether the view's content is plain text (no inline element).
      #
      # @return [Boolean]
      def plain?
        VOCABULARY.none? { |name| Array(public_send(name)).any? }
      end

      # The text runs and the inline elements in document order: a String for
      # a text run, an {Element} for a tag. Document order is the one the
      # parse recorded (lutaml-model's element order); a view built without a
      # parse lists the text runs first, then the elements.
      #
      # @return [Array<String, Element>]
      def nodes
        order = element_order
        return declared_nodes unless order.is_a?(Array) && !order.empty?

        ordered_nodes(order)
      end

      # Read a marked-up string as mixed content. A string without a tag is
      # one text run without a parse (the Sanitizer's own rule — a bare `<`
      # in plain text is not markup), and so is content that does not parse.
      #
      # @param markup [String, nil] the stored marked-up content
      # @return [Relaton::Bib::InlineContent]
      def self.from_markup(markup)
        markup = markup.to_s
        return new if markup.empty?
        return new(text: [markup]) unless Sanitizer::TAG_RX.match?(markup)

        from_xml("<#{ROOT}>#{markup}</#{ROOT}>")
      rescue Lutaml::Model::InvalidFormatError
        new(text: [markup])
      end

      private

      # @return [Array<String, Element>]
      def declared_nodes
        Array(text) + VOCABULARY.flat_map { |name| Array(public_send(name)) }
      end

      # @param order [Array] the parsed element order
      # @return [Array<String, Element>]
      def ordered_nodes(order)
        element_to_attr = element_attr_map
        seen = Hash.new(0)
        order.filter_map { |node| node_item(node, element_to_attr, seen) }
      end

      # @return [Hash{String => Symbol}] element name → collection attribute
      def element_attr_map
        self.class.mappings_for(:xml, lutaml_register)
          .mapping_elements_hash.each_value
          .flat_map { |rules| Array(rules).map { |rule| [rule.name, rule.to] } }
          .to_h
      end

      # @return [String, Element, nil] the item an element-order node names
      def node_item(node, element_to_attr, seen)
        return node.text_content if node.text?
        return unless node.element?

        attr = element_to_attr[node.name]
        collection_item(attr, seen) if attr
      end

      # @return [Element, Array, nil] the next item of the element's collection
      def collection_item(attr, seen)
        collection = public_send(attr)
        return collection unless collection.is_a?(Array)

        item = collection[seen[attr]]
        seen[attr] += 1
        item
      end
    end
  end
end
