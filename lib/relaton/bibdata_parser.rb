# frozen_string_literal: true

require "moxml"

module Relaton
  # The library-level bibdata reader (relaton#593): parse a bibdata/bibitem
  # XML string and dispatch it to the flavor processor its first
  # docidentifier names. This is the one packaged entry point for the
  # operation — `Relaton.parse_bibdata`, the CLI's `parse_xml`, and
  # `Relaton::Bibdata.from_xml` all delegate here, so no consumer has to
  # reach into the Cli layer for it.
  module BibdataParser
    module_function

    # @param xml [String, nil] a bibdata/bibitem document in any namespace
    # @return [Relaton::Core::BibliographicItem, nil] the flavor's item, or a
    #   plain item for a type no processor claims; nil for a nil or an
    #   unparseable source
    # @raise [StandardError] anything that is not an unreadable source: an
    #   error a processor raises is a flavor bug or a caller bug, and it
    #   surfaces (the rescue the original Cli method kept)
    def parse(xml)
      return unless xml

      doc = Moxml.new.parse(xml)
      plain = without_namespaces(doc)
      if (proc = processor_for(doc))
        proc.from_xml(plain)
      else
        Relaton::Bib::Item.from_xml(plain)
      end
    rescue Moxml::ParseError
      nil
    end

    # Parse a bibdata/bibitem YAML hash and dispatch it to the flavor
    # processor its `ext.flavor` (or first docidentifier) names — the YAML
    # twin of {parse} (relaton#593).
    #
    # @param hash [Hash] a bibdata/bibitem as parsed YAML
    # @return [Relaton::Core::BibliographicItem, nil]
    def parse_yaml(hash)
      return unless hash.is_a?(Hash)

      yaml = hash.to_yaml
      flavor = hash.dig("ext", "flavor") || yaml_docid_type(hash["docidentifier"])
      if (proc = Relaton::Db::Registry.instance.by_type(flavor))
        begin
          proc.from_yaml yaml
        rescue RuntimeError
          Relaton::Bib::Item.from_yaml yaml
        end
      else
        Relaton::Bib::Item.from_yaml yaml
      end
    end

    # @param docid [Hash, Array, nil] the YAML docidentifier entry
    # @return [String, nil] its type, else the first word of its content
    def yaml_docid_type(docid)
      did = docid.is_a?(Array) ? docid.first : docid
      return unless did.is_a?(Hash)

      did["type"] || did["content"]&.match(/^\w+/)&.to_s
    end
    private_class_method :yaml_docid_type

    # The processor named by the first docidentifier's type, else by the
    # first word of its text.
    #
    # @param doc [Moxml::Document]
    # @return [Relaton::Core::Processor, nil]
    def processor_for(doc)
      docid = doc.xpath("//*[local-name()='docidentifier']").first
      proc = processor_by_docid_type(docid)
      return proc if proc

      Relaton::Db::Registry.instance.by_type(docid&.text&.match(/^\w+/)&.to_s)
    end

    # @param docid [Moxml::Element, nil]
    # @return [Relaton::Core::Processor, nil]
    def processor_by_docid_type(docid)
      type = docid&.[]("type")
      return unless type

      Relaton::Db::Registry.instance.by_type(type)
    end

    # The root element as XML, with every element and attribute in no
    # namespace (`xml:` attributes keep their prefix). The lutaml-model
    # mappings are namespace-free: they skip a prefixed element, and a
    # nested `relation/bibitem` in a default namespace raises in
    # lutaml-model 0.8.175 (it calls `mappings_for` on `Bib::ItemData`).
    # Moxml cannot drop a namespace in place, so this builds a copy.
    #
    # @param doc [Moxml::Document]
    # @return [String]
    def without_namespaces(doc)
      plain = Moxml.new.create_document
      plain.add_child plain_element(plain, doc.root)
      plain.root.to_xml
    end

    # @param doc [Moxml::Document] the document the copy belongs to
    # @param src [Moxml::Element]
    # @return [Moxml::Element]
    def plain_element(doc, src)
      elm = doc.create_element(src.name)
      # An attribute in no namespace wins over a prefixed one of the
      # same local name (`type` over `a:type`).
      src.attributes.sort_by { |a| a.namespace ? 0 : 1 }.each do |attr|
        elm[plain_name(attr)] = attr.value
      end
      src.children.each { |child| elm.add_child plain_node(doc, child) }
      elm
    end
    private_class_method :plain_element

    # @param attr [Moxml::Attribute]
    # @return [String] the local name; an `xml:` attribute keeps its prefix
    def plain_name(attr)
      attr.namespace&.prefix == "xml" ? "xml:#{attr.name}" : attr.name
    end
    private_class_method :plain_name

    # An entity reference (`&nbsp;`) stays as its text: lutaml-model cannot
    # read an entity it has no declaration for, the way `XmlTree.escape`
    # escapes its `&`. A processing instruction becomes an empty text.
    #
    # @param doc [Moxml::Document]
    # @param src [Moxml::Node]
    # @return [Moxml::Node]
    def plain_node(doc, src)
      case src
      when Moxml::Element then plain_element(doc, src)
      when Moxml::Cdata then doc.create_cdata(src.content)
      when Moxml::Text then doc.create_text(src.content)
      when Moxml::Comment then doc.create_comment(src.content)
      when Moxml::EntityReference then doc.create_text("&#{src.name};")
      else doc.create_text("")
      end
    end
    private_class_method :plain_node
  end
end
