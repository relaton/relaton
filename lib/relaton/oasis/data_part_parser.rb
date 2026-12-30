module Relaton
  module Oasis
    # Parser for OASIS part document.
    class DataPartParser
      include DataParserUtils

      Committee = Struct.new(:name, :uris)

      #
      # Initialize parser.
      #
      # @param [Moxml::Element] node document node
      #
      def initialize(node, errors = {}, agent: nil)
        @node = node
        @errors = errors
        @agent = agent
      end

      def text
        return @text if @text

        sibling_xpath = "./strong/following-sibling::text()" \
                        "|./span[strong]/following-sibling::text()"
        if @node.at_xpath(sibling_xpath)
          nodes_xpath = "./strong/following-sibling::node()" \
                        "|./span[strong]/following-sibling::node()"
          @text = @node.xpath(nodes_xpath).text.strip
        else
          @text = @node.xpath("./following-sibling::p[1][em]").text.strip
        end
      end

      def title
        return @title if @title

        xpath = "./span[@class='citationTitle' " \
                "or @class='citeTitle']|./em|./i"
        t = @node.at_xpath(xpath)
        @title = if t
                   t.text
                 else
                   m = text.match(/(?<content>.+)\s(?:Edited|\d{2}\s\w+\d{4})/)
                   m ? m[:content] : text
                 end.strip
      end

      #
      # Parse document.
      #
      # @return [ItemData] bibliographic item data
      #
      def parse # rubocop:disable Metrics/MethodLength
        ItemData.new(
          type: "standard",
          title: parse_title,
          docidentifier: parse_docid,
          source: parse_link,
          docnumber: parse_docnumber,
          date: parse_date,
          abstract: parse_abstract,
          language: ["en"],
          script: ["Latn"],
          relation: parse_relation,
          contributor: parse_contributor,
          ext: create_ext,
        )
      end

      #
      # Parse title.
      #
      # @return [Array<Bib::Title>] title
      #
      def parse_title
        result = [Bib::Title.new(type: "main", content: title,
                                 language: "en", script: "Latn")]
        @errors[:part_title] &&= result.empty?
        result
      end

      #
      # Parse document number.
      #
      # @return [String] document number
      #
      def parse_docnumber
        ref = @node.at_xpath("./span/strong|./strong|./b/span")
        num = ref.text.match(/[^\[\]]+/).to_s
        id = parse_errata(num)
        # some part refs need "Pt" to distinguish from root doc
        id += "-Pt" if %w[CMIS-v1.1 DocBook-5.0 XACML-V3.0 mqtt-v3.1.1
                          OData-JSON-Format-v4.0].include?(id)
        result = parse_part parse_spec id
        @errors[:part_docnumber] &&= result.nil?
        result
      end

      #
      # Parse link.
      #
      # @return [Array<Bib::Uri>] link
      #
      def parse_link
        result = [Bib::Uri.new(type: "src", content: link_node[:href])]
        @errors[:part_link] &&= result.empty?
        result
      end

      #
      # Parse date.
      #
      # @return [Array<Bib::Date>] bibliographic dates
      #
      def parse_date
        match = text.match(/(?<on>\d{1,2}\s\w+\s\d{4})/)
        result = match ? [Bib::Date.new(at: Date.parse(match[:on]).to_s, type: "issued")] : []
        @errors[:part_date] &&= result.empty?
        result
      end

      def parse_abstract # rubocop:disable Metrics/MethodLength
        result = if page
                   xpath = "//p[preceding-sibling::p" \
                           "[starts-with(., 'Abstract')]][1]"
                   page.xpath(xpath).map do |p|
                     cnt = p.text.gsub(/[\r\n]+/, " ").strip
                     Bib::Abstract.new(
                       content: cnt, language: "en", script: "Latn",
                     )
                   end
                 else
                   []
                 end
        @errors[:part_abstract] &&= result.empty?
        result
      end

      #
      # Parse editorial group as contributors.
      #
      # @return [Array<Bib::Contributor>] editorial group contributors
      #
      def parse_editorialgroup_contributor
        result = committees.empty? ? [] : [editorialgroup_contributor]
        @errors[:part_editorialgroup_contributor] &&= result.empty?
        result
      end

      def committee_subdivisions
        committees.map do |committee|
          name = Bib::TypedLocalizedString.new(content: committee.name)
          Bib::Subdivision.new(type: "technical-committee", name: [name])
        end
      end

      def editorialgroup_contributor
        org = Bib::Organization.new(
          name: [Bib::TypedLocalizedString.new(content: "OASIS")],
          subdivision: committee_subdivisions,
        )
        desc = [Bib::LocalizedMarkedUpString.new(content: "committee")]
        role = Bib::Contributor::Role.new(type: "author", description: desc)
        Bib::Contributor.new(organization: org, role: [role])
      end

      #
      # Read the technical committees of the page.
      #
      # @return [Array<Committee>] committees, a committee with no link has
      #   no URI
      #
      def committees
        return [] unless page

        @committees ||= labelled_committees || linked_committees(
          page.xpath("//p[preceding-sibling::p" \
                     "[starts-with(., 'Technical')]][1]//a"),
        )
      end

      def labelled_committees
        lines = labelled_lines("Technical Committee")
        return if lines.empty?

        lines.flat_map do |line|
          linked = linked_committees(line.links)
          linked.empty? ? [Committee.new(line.text, [])] : linked
        end
      end

      def linked_committees(links)
        links.reject { |link| email_link?(link) }.map do |link|
          uri = Bib::Uri.new(type: "uri", content: link[:href])
          Committee.new(link.text.strip, [uri])
        end
      end

      #
      # Parse relation.
      #
      # @return [Array<Bib::Relation>] document relations
      #
      def parse_relation
        parser = DataParser.new(@node.at_xpath("./ancestor::details"), @errors, agent: @agent)
        fref = parser.parse_docid[0].content
        bib = ItemData.new(formattedref: Bib::Formattedref.new(content: fref))
        result = [Bib::Relation.new(type: "partOf", bibitem: bib)]
        @errors[:part_relation] &&= result.empty?
        result
      end

      def parse_authorizer
        result = committees.map { |committee| authorizer(committee) }
        @errors[:part_authorizer] &&= result.empty?
        result
      end

      def authorizer(committee)
        name = committee.name.gsub(/[\r\n]+/, " ")
        org = Bib::Organization.new(
          name: [Bib::TypedLocalizedString.new(content: name)],
          uri: committee.uris,
        )
        desc = [Bib::LocalizedMarkedUpString.new(content: "Committee")]
        role = Bib::Contributor::Role.new(type: "authorizer", description: desc)
        Bib::Contributor.new(organization: org, role: [role])
      end

      def link_node
        @link_node = @node.at_xpath("./a|./following-sibling::p[1]/a")
      end

      #
      # Parse technology area.
      #
      # @return [Array<String>] technology areas
      #
      def parse_technology_area
        result = super(@node.at_xpath("./ancestor::details"))
        @errors[:part_technology_area] &&= result.empty?
        result
      end
    end
  end
end
