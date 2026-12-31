require_relative "../core/http_agent"
require_relative "browser_agent"

module Relaton
  module Oasis
    # Common methods for document and part parsers.
    module DataParserUtils
      RETRIABLE_PAGE_ERRORS = [
        Errno::ETIMEDOUT,
        Net::OpenTimeout,
        Ferrum::TimeoutError,
        Ferrum::StatusError,
      ].freeze
      LABEL = /\A[^:(]+:\z/
      CITED_EDITORS = /(?<=Edited\sby\s).+?(?=(?<!\b\p{Lu})\.|\z)/m
      SURNAME_PARTICLE = /\A(?:van|von|den?|der|du|di|la|le)\z/i
      NO_PERSON = "Not Applicable".freeze
      ParagraphLine = Struct.new(:text, :links)

      #
      # Parse contributor.
      #
      # @return [Array<Bib::Contributor>] contributors
      #
      def parse_contributor
        result = publisher_oasis + parse_authorizer +
          parse_editorialgroup_contributor +
          parse_chairs + parse_editors
        @errors[:contributor] &&= result.empty?
        result
      end

      def publisher_oasis
        org = Bib::Organization.new(
          name: [Bib::TypedLocalizedString.new(content: "OASIS")],
          uri: [Bib::Uri.new(type: "uri", content: "https://www.oasis-open.org/")],
        )
        role = [
          Bib::Contributor::Role.new(
            type: "authorizer",
            description: [Bib::LocalizedMarkedUpString.new(
              content: "Standards Development Organization",
            )],
          ),
          Bib::Contributor::Role.new(type: "publisher"),
        ]
        [Bib::Contributor.new(organization: org, role: role)]
      end

      def parse_editors_from_text
        result = cited_editor_names.map do |name|
          role = Bib::Contributor::Role.new(type: "editor")
          Bib::Contributor.new(role: [role], person: create_person(name))
        end
        @errors[:editors] &&= result.empty?
        result
      end

      def cited_editor_names
        text.to_s[CITED_EDITORS].to_s.split(/,?\s+and\s+|,\s*/)
          .select { |name| person_name?(name) && !name.match?(/\d/) }
      end

      def page
        return @page if defined? @page

        @page = nil
        return @page unless link_node && link_node[:href].match?(/\.html$/)

        if @agent
          doc = retry_page(link_node[:href], @agent)
          @page = doc if doc && @agent.last_status == 200
        else
          # No injected agent (e.g. unit tests with VCR cassettes): fall back
          # to a plain HTTP request — VCR can intercept it.
          begin
            resp = retry_page(link_node[:href], Relaton::Core::HttpAgent.new)
            @page = resp if resp && resp.code == "200"
          rescue Relaton::Core::HttpError => e
            raise unless %w[403 404 503].include?(e.response_code)
          end
        end
      end

      #
      # Retry to get page.
      #
      # @param [String] url page URL
      # @param [#get] agent HTTP client responding to #get(url)
      # @param [Integer] retries number of retries
      #
      # @return [Moxml::Document, Relaton::Core::HttpPage, nil] page or nil
      #
      def retry_page(url, agent, retries = 3)
        sleep 1 # to avoid 429 error
        agent.get url
      rescue *RETRIABLE_PAGE_ERRORS => e
        retry if (retries -= 1).positive?
        Util.error "Failed to get page `#{url}`\n#{e.message}"
        nil
      end

      def parse_chairs
        result = page ? chairs_from_page : []
        @errors[:chairs] &&= result.empty?
        result
      end

      def parse_editors
        result = page ? editors_from_page : []
        result = parse_editors_from_text if result.empty?
        @errors[:editors] &&= result.empty?
        result
      end

      def chairs_from_page
        lines = labelled_lines("Chair")
        lines = person_lines(chair_paragraphs) if lines.empty?
        lines.filter_map do |line|
          create_contribution_info(line, "editor", ["Chair"])
        end
      end

      def editors_from_page
        lines = labelled_lines("Editor")
        lines = person_lines(editor_paragraphs) if lines.empty?
        lines.filter_map { |line| create_contribution_info(line, "editor") }
      end

      def person_lines(paragraphs)
        paragraphs.map { |p| ParagraphLine.new(p.text, p.xpath(".//a[@href]")) }
      end

      def chair_paragraphs
        xpath = "//p[preceding-sibling::p[starts-with(., 'Chair')]]" \
                "[following-sibling::p[starts-with(., 'Editor')]]"
        page.xpath(xpath).take_while { |p| !label_paragraph?(p) }
      end

      def editor_paragraphs
        page.xpath("//p[contains(@class, 'Contributor') and " \
                   "preceding-sibling::p[starts-with(., 'Editor')] and " \
                   "following-sibling::p[contains(@class, 'Title')]]")
      end

      #
      # Read the lines of a paragraph that has a label and its values.
      #
      # @param [String] label label in the singular, without the colon
      #
      # @return [Array<ParagraphLine>] lines after the label, empty if the
      #   values are in separate paragraphs
      #
      def labelled_lines(label)
        singular_or_plural = /\A#{label}(?:s|\(s\))?:\z/
        page.xpath("//p[starts-with(., '#{label}')][br]").each do |p|
          first_line, *lines = paragraph_lines(p)
          next unless first_line.text.match?(singular_or_plural)

          lines.reject! { |line| line.text.empty? }
          return lines if lines.any?
        end
        []
      end

      def label_paragraph?(paragraph)
        first_line = paragraph_lines(paragraph).first
        return false unless first_line

        first_line.text.match?(LABEL) || first_line.text.start_with?("Editor")
      end

      def paragraph_lines(paragraph)
        paragraph.children.to_a
          .slice_after { |node| node.name == "br" }
          .map { |nodes| paragraph_line(nodes) }
      end

      def paragraph_line(nodes)
        text = nodes.reject(&:comment?).map(&:text).join
        links = nodes.flat_map do |node|
          node.xpath("descendant-or-self::a[@href]").to_a
        end
        ParagraphLine.new(text.gsub(/[[:space:]]+/, " ").strip, links)
      end

      def create_contribution_info(line, type, description = [])
        name = line.text.match(/^[^(]+/).to_s.strip
        return nil unless name.match?(/\A\p{L}/) && person_name?(name)

        email, org = line.links
        entity = create_person name, email, org
        desc = description.map { |d| Bib::LocalizedMarkedUpString.new(content: d) }
        role = Bib::Contributor::Role.new(type: type, description: desc)
        Bib::Contributor.new(role: [role], person: entity)
      end

      def create_person(name, email = nil, org = nil)
        forename, surname = split_name(name)
        fn = Bib::FullNameType::Forename.new(content: forename, language: "en",
                                             script: "Latn")
        sn = Bib::LocalizedString.new(content: surname, language: "en",
                                      script: "Latn")
        fullname = Bib::FullName.new(surname: sn, forename: [fn])
        Bib::Person.new(name: fullname, email: person_email(email),
                        affiliation: person_affiliation(org))
      end

      #
      # Divide a printed name into a forename and a surname.
      #
      # @param [String] name name, an affiliation or an email can follow it
      #
      # @return [Array(String, String), Array(String, nil)] forename, surname
      #
      def split_name(name)
        words = name_words(name)
        return [words.first, nil] if words.size < 2

        particle = words[1..-2].index { |word| word.match?(SURNAME_PARTICLE) }
        surname_start = particle ? particle + 1 : -1
        [words[0...surname_start].join(" "), words[surname_start..].join(" ")]
      end

      #
      # Tell a printed name from the other text that a list of persons can have:
      # a placeholder (`None`), a URI or a sentence.
      #
      # @param [String] name name, an affiliation or an email can follow it
      #
      # @return [Boolean] true if the text has the form of a full name
      #
      def person_name?(name)
        words = name_words(name)
        return false if words.size < 2 || words.join(" ") == NO_PERSON

        words.none? do |word|
          word.match?(/\A\p{Ll}/) && !word.match?(SURNAME_PARTICLE)
        end
      end

      def name_words(name)
        name[/\A[^,<]*/].sub(/\set\s+al\.?\s*\z/, "")
          .split(/[[:space:]]+/).reject(&:empty?)
      end

      def person_email(email)
        return [] unless email

        href = email[:href]
        if href.start_with?("mailto:")
          [href.split(":")[1]]
        elsif (cf_email = email.at_xpath(".//span[@data-cfemail]"))
          decoded = decode_cf_email(cf_email["data-cfemail"])
          return [] if decoded.empty?

          # Cloudflare obfuscates ASCII email characters in the data-cfemail
          # span but leaves non-ASCII characters (e.g. the Latin "fl" ligature
          # U+FB02) as plain text outside the span. Concatenate any sibling
          # text and NFKC-normalize so ligatures become their ASCII equivalent.
          prefix = cf_email.xpath("./preceding-sibling::node()").map(&:text).join
          suffix = cf_email.xpath("./following-sibling::node()").map(&:text).join
          [(prefix + decoded + suffix).unicode_normalize(:nfkc)]
        else
          []
        end
      end

      def email_link?(link)
        link[:href].to_s.start_with?("mailto:") ||
          !link.at_xpath(".//span[@data-cfemail]").nil?
      end

      def decode_cf_email(encoded)
        bytes = [encoded].pack("H*").bytes
        key = bytes.first
        bytes[1..].map { |b| (b ^ key).chr }.join
      end

      def person_affiliation(org)
        return [] unless org

        org_name = org.text.gsub(/[\r\n]+/, " ")
        organization = Bib::Organization.new(
          name: [Bib::TypedLocalizedString.new(content: org_name)],
          uri: [Bib::Uri.new(type: "uri", content: org[:href])],
        )
        [Bib::Affiliation.new(organization: organization)]
      end

      #
      # Parse document identifier specification.
      #
      # @param [String] num document number
      #
      # @return [String] document identifier with specification if needed
      #
      def parse_spec(num)
        case text
        when /OASIS Project Specification (\d+)/ then "#{num}-PS#{$1}"
        when /Committee Specification (\d+)/ then "#{num}-CS#{$1}"
        else num
        end
      end

      #
      # Parse document identifier part.
      #
      # @param [String] docid document identifier
      #
      # @return [String] document identifier with part if needed
      #
      def parse_part(docid)
        return docid if docid.match?(/(?:Part|Pt)\d+/i)

        case title
        when /Part\s(\d+)/ then "#{docid}-Pt#{$1}"
        else docid
        end
      end

      #
      # Parse document identifier errata.
      #
      # @param [String] id document identifier
      #
      # @return [String] document identifier with errata if needed
      #
      def parse_errata(id)
        return id.sub("errata", "Errata") if id.match?(/errata\d+/i)

        case title
        when /Plus\sErrata\s(\d+)/ then "#{id}-plus-Errata#{$1}"
        when /Errata\s(\d+)/ then "#{id}-Errata#{$1}"
        else id
        end
      end

      #
      # Parse document identifier.
      #
      # @return [Array<Relaton::Oasis::Docidentifier>] document identifier
      #
      def parse_docid
        id = "OASIS #{parse_docnumber}"
        docid = Docidentifier.new(type: "OASIS", content: id, primary: true)
        record_unparseable_id docid
        result = [docid]
        @errors[:docid] &&= result.empty?
        result
      end

      #
      # Surface an id pubid could not parse through the shared error-reporting
      # machinery, so the crawl's "Error fetching documents" GitHub issue names
      # it instead of dropping it silently in the action log.
      #
      # `Core::DataFetcher#report_errors` logs a **String** value verbatim as
      # the message (a boolean means "this field failed for every record" and
      # takes its message from the key), and the parsers share the fetcher's own
      # `@errors` hash, so an entry written here reaches the issue unchanged.
      #
      # **Why here and not only in the fetcher.** W3C, 3GPP and ISO record this
      # at index time, where the output file is known. OASIS records it at build
      # time as well, because this is the one place EVERY id is built — the part
      # ids that only ever become a relation's `formattedref`
      # (`DataParser#parse_relation`, `DataPartParser#parse_relation`) never
      # reach `DataFetcher#save_doc`, so an index-time hook alone cannot see
      # them. `DataFetcher#add_to_index` keys its own entry on the same id
      # string, so a document that IS saved reports once, through the fetcher's
      # message, which additionally names the file.
      #
      # The docidentifier is returned either way: the document is still written,
      # it is only left out of the index — `Relaton::Index` rejects the WHOLE
      # index if a single row fails to deserialize.
      #
      # @param docid [Relaton::Oasis::Docidentifier] the id just built
      #
      def record_unparseable_id(docid)
        return if docid.pubid

        content = docid.content.to_s
        @errors[content] = "Unparseable primary id `#{content}` was not indexed"
      end

      #
      # Parse document type.
      #
      # @return [Doctype] document type
      #
      def parse_doctype
        type = case text
               when /OASIS Project Specification/, /Committee Specification/
                 "specification"
               when /Technical Memorandum/ then "memorandum"
               when /Technical Resolution/ then "resolution"
               else "standard"
               end
        result = Doctype.new(content: type)
        @errors[:doctype] &&= result.nil?
        result
      end

      #
      # Parse technology area.
      #
      # @return [Array<String>] technology areas
      #
      def parse_technology_area(node)
        xpath = "./summary/div/div" \
                "/ul[@class='technology-areas__list']/li/a"
        result = node.xpath(xpath).map do |ta|
          ta.text.strip.gsub(/\s/, "-")
            .sub("development", "Development")
        end
        @errors[:technology_area] &&= result.empty?
        result
      end

      def create_ext
        Ext.new(
          doctype: parse_doctype,
          flavor: "oasis",
          technology_area: parse_technology_area,
        )
      end
    end
  end
end
