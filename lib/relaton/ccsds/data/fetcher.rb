require "yeptris"
require "json"
require_relative "../../core/http_agent"
require_relative "../../index"
require "pubid"
require_relative "../../ccsds"
require_relative "parser"

module Relaton
  module Ccsds
    class DataFetcher < Relaton::Core::DataFetcher
      TRRGX = /\s-\s\w+\sTranslated$/

      def agent
        return @agent if @agent

        @agent = Relaton::Core::HttpAgent.new
        @agent.request_headers = { "Accept" => "application/json;odata=verbose" }
        @agent
      end

      # Pubid index (index-v2): `:id` is the lean pubid hash. index-v1 (the
      # pubid-v1 hash index for the released gem line) is rebuilt separately by
      # the data repo's build_index_v1.rb, in its own process with a pubid-v1
      # bundle, because pubid v1 and v2 both define Pubid::Ccsds::Identifier and
      # cannot coexist here.
      def index
        @index ||= Relaton::Index.find_or_create(
          :ccsds, file: "#{INDEXFILE}.yaml", pubid_class: Pubid::Ccsds::Identifier
        )
      end

      def fetch(_source = nil)
        fetch_docs "https://ccsds.org/publications/ccsdsallpubs/"
        index.save
      end

      #
      # Fetch documents from url
      #
      # @param [String] url
      #
      # @return [void]
      #
      def fetch_docs(url)
        resp = agent.get(url)
        json = Relaton::Json.parse_external resp.body.match(/const config = (.*);/)[1]
        @array = json["data"].map { |doc| parse_and_save doc, json["data"] }
      end

      #
      # Parse document and save to file
      #
      # @param [Hash] doc document data
      # @param [Array<Array<String>>] data collection of documents
      #   0 - empty
      #   1 - center/a HTML element with href to PDF
      #   2 - a HTML element with href to HTML and document ID content (e.g. "CCSDS 123.0-B-1")
      #   3 - document title
      #   4 - document series (e.g. "Blue Book", "Silver Book", etc)
      #   5 - issue number
      #   6 - publication date (e.g. "August 2020")
      #   7 - abstract
      #   8 - Working Group as `{WG name} <a href="{path}" ...`
      #   9 - ISO Equivalent as `{ISO id} <a href="{uri}" ...`
      #  10 - Patent Licensing. Some docs has this field. Content is same and looks not useful.
      #  11 - Extra Information. Looks not useful.
      #
      # @return [void]
      #
      def parse_and_save(doc, data)
        bibitem = DataParser.new(doc, data).parse
        if doc[4] == "Silver Book"
          predecessor = DataParser.new(doc, data, bibitem).parse
          save_bib predecessor
        end
        save_bib bibitem
      end

      #
      # Save bibitem to file
      #
      # @param [Relaton::Ccsds::Item] bib bibitem
      #
      # @return [void]
      #
      def save_bib(bib) # rubocop:disable Metrics/AbcSize
        search_instance_translation bib
        file = output_file(bib.docidentifier.first.content)
        merge_links bib, file
        File.write file, serialize(bib), encoding: "UTF-8"
        index.add_or_update Pubid::Ccsds::Identifier.parse(bib.docidentifier.first.content), file
      rescue StandardError => e
        puts "Failed to save #{bib.docidentifier.first.content}: #{e.message}\n#{e.backtrace[0..5].join("\n")}"
      end

      #
      # Search translation and instance relation
      #
      # @param [Relaton::Ccsds::Item] bib translation bibitem
      #
      # @return [void]
      #
      def search_instance_translation(bib)
        pubid = bib.docidentifier.first.pubid
        return unless pubid # unparseable content: no relation to search

        bibid = pubid.exclude(:language)
        if bibid == pubid
          search_translations bibid, bib # no language: this is an instance
        else
          search_relations bibid, bib # has a language: this is a translation
        end
      end

      #
      # Search instance or translation relation
      #
      # @param [Pubid::Ccsds::Identifier] bibid_pid language-less instance id
      # @param [Relaton::Ccsds::ItemData] bib instance or translation bibitem
      #
      # @return [void]
      #
      def search_relations(bibid_pid, bib)
        # search(bibid_pid) narrows candidates by number via binary search first.
        index.search(bibid_pid) do |row|
          # Match language-agnostically: `bibid_pid` is language-less, so a
          # translated row and the instance both match. `===` cannot do this —
          # pubid declares CCSDS `language` `subset_strict`, so a nil reference
          # language means "has none" instead of "any". Mirrors `HitCollection`.
          next unless row[:id].exclude(:language) == bibid_pid
          next if row[:id] == bib.docidentifier.first.pubid # exclude the document's own row

          create_relations bib, row[:file]
        end
      end

      def search_translations(bibid_pid, bib)
        # will call create_instance_relation if
        # there are same identifiers in index but with word "Translated"
        # search(bibid_pid) narrows candidates by number via binary search first.
        index.search(bibid_pid) do |row|
          # Only translated rows (`row[:id].language`), matched language-agnostically.
          next unless row[:id].language && row[:id].exclude(:language) == bibid_pid

          create_instance_relation bib, row[:file]
        end
      end

      #
      # Create translation or instance relation and save to file
      #
      # @param [Relaton::Ccsds::ItemData] bib bibliographic item
      # @param [String] file translation or instance file
      #
      # @return [void]
      #
      def create_relations(bib, file)
        inst = parse_file file
        type1, type2 = translation_relation_types(inst)
        create_relation(inst, type1) { |rel| bib.relation << rel }
        create_relation(bib, type2) { |rel| inst.relation << rel }
        File.write file, serialize(inst), encoding: "UTF-8"
      end

      def parse_file(file)
        case @format
        when "yaml" then Item.from_yaml File.read(file, encoding: "UTF-8")
        when "xml" then Item.from_xml File.read(file, encoding: "UTF-8")
        else
          raise "Unknown format #{@format}"
        end
      end

      #
      # Translation or instance relation types
      #
      # @param [Relaton::Ccsds::ItemData] bib bibliographic item
      #
      # @return [Array<String>] relation types
      #
      def translation_relation_types(bib)
        if bib.docidentifier.first.content.match?(TRRGX)
          ["hasTranslation"] * 2
        else
          ["instanceOf", "hasInstance"]
        end
      end

      #
      # Create instance relation and save to file
      #
      # @param [Relaton::Ccsds::Item] bib bibliographic item
      # @param [String] file file name
      #
      # @return [void]
      #
      def create_instance_relation(bib, file)
        inst = parse_file file
        create_relation(inst, "hasInstance") { |rel| bib.relation << rel }
        create_relation(bib, "instanceOf") { |rel| inst.relation << rel }
        File.write file, serialize(inst), encoding: "UTF-8"
      end

      #
      # Create relation
      #
      # @param [Relaton::Ccsds::Item] bib the related bibliographic item
      # @param [String] type type of relation
      #
      # @return [Relaton::Bib::Relation] relation
      #
      def create_relation(bib, type)
        bib_docid = bib.docidentifier.first
        return unless bib_docid

        docid = Bib::Docidentifier.from_yaml(bib_docid.to_yaml)
        rel = Relaton::Bib::ItemData.new docidentifier: [docid], formattedref: Relaton::Bib::Formattedref.new(content: bib_docid.content.dup)
        yield Relaton::Bib::Relation.new(type: type, bibitem: rel)
      end

      #
      # Merge identical documents with different links (updaes given bibitem)
      #
      # @param [Relaton::Ccsds::Item] bib bibliographic item
      # @param [String] file path to existing document
      #
      # @return [void]
      #
      def merge_links(bib, file) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength
        # skip merging when new file
        unless @files.include?(file)
          @files << file
          return
        end

        puts "(#{file}) file already exists. Trying to merge links ..."

        bib2 = parse_file file
        bib2.source.each do |src|
          next if bib.source.any? { |s| s.type == src.type }

          bib.source << src
        end
        Util.info "links are merged.", key: file
      end

      def to_yaml(bib) = bib.to_yaml
      def to_xml(bib) = bib.to_xml(bibdata: true)
      def to_bibxml(bib) = bib.to_rfcxml
    end
  end
end
