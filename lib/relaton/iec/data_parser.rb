require_relative "../shareable"

module Relaton
  module Iec
    class DataParser
      include Core::ArrayWrapper

      DOMAIN = "https://webstore.iec.ch".freeze

      # The Harmonized API serves published records with a status WORD;
      # the harmonized stage system (ISO/IEC Directives Part 1) wants the
      # numeric code (relaton#519). 60.60 is "International Standard
      # published". The four end-of-life words all sit at 95.99
      # "Withdrawal of International Standard": by the time the API
      # serves REVISED/REPLACED/MERGED the newer record is already
      # published and this edition is withdrawn - 90.92 ("to be
      # revised") is a review-DECISION state that never persists into a
      # bibliographic record, and ISO's own corpus records superseded
      # editions at 95.99 with no stage-90 records at all
      # (metanorma-iso#1067 wants IEC to match ISO's treatment). The
      # original word rides along in ext.stagename, so the mapping is
      # reversible at render time. An unmapped word raises: the table is
      # the contract, and a new API word is a spec change to make
      # deliberately, not silently.
      HARMONIZED_STATUS = Relaton::Shareable.deep_freeze({
        "PUBLISHED" => %w[60 60],
        "REVISED" => %w[95 99],
        "REPLACED" => %w[95 99],
        "WITHDRAWN" => %w[95 99],
        "MERGED" => %w[95 99],
      })

      ATTRS = %i[
        type docidentifier language script title date contributor
        status edition abstract copyright source relation place ext
      ].freeze

      ABBREVS = Relaton::Shareable.deep_freeze({
        "ISO" => ["International Organization for Standardization", "www.iso.org"],
        "IEC" => ["International Electrotechnical Commission", "www.iec.ch"],
        "IEEE" => ["Institute of Electrical and Electronics Engineers", "www.ieee.org"],
        "ASTM" => ["American Society of Testing Materials", "www.astm.org"],
        "CISPR" => ["International special committee on radio interference", "www.iec.ch"],
      })

      DOCTYPES = Relaton::Shareable.deep_freeze({
        "IS" => "international-standard",
        "TR" => "technical-report",
        "TS" => "technical-specification",
        "PAS" => "publicly-available-specification",
        "SRD" => "system-reference-deliverable",
      })

      #
      # Initialize new instance.
      #
      # @param [Hash] pub document data
      #
      def initialize(pub, errors = {})
        @pub = pub
        @errors = errors
      end

      #
      # Parse document.
      #
      # @return [RelatonIec::IecBibliographicItem] bib item
      #
      def parse
        args = ATTRS.each_with_object({}) { |a, h| h[a] = send a }
        ItemData.new(**args)
      end

      private

      def type = "standard"

      #
      # Parse document identifiers.
      #
      # @return [Array<Relaton::Bib::Docidentifier>] document identifiers
      #
      def docidentifier
        result = [iec_docid, urn_docid].compact
        @errors[:docidentifier] &&= result.empty?
        result
      end

      def iec_docid
        pubid = ::Pubid::Iec::Identifier.parse(@pub["reference"])
        Docidentifier.new(content: pubid, type: "IEC", primary: true)
      rescue StandardError => e
        Util.warn "Failed to parse IEC identifier `#{@pub['reference']}`: #{e.message}"
        Docidentifier.new(content: @pub["reference"], type: "IEC", primary: true)
      end

      def urn_docid
        pubid = parse_urn_pubid
        return unless pubid

        Docidentifier.new(content: pubid, type: "URN")
      end

      def parse_urn_pubid
        if @pub["urnAlt"]&.first
          urnid = "urn:#{@pub['urnAlt'][0]}"
          begin
            return ::Pubid::Iec::Identifier.parse(urnid)
          rescue StandardError => e
            Util.warn "Failed to parse URN `#{urnid}`: #{e.message}"
          end
        end
        ::Pubid::Iec::Identifier.parse(@pub["reference"])
      rescue StandardError
        nil
      end

      #
      # Parse languages.
      #
      # @return [Array<String>] languages
      #
      def language
        result = @pub["title"].map { |t| t["lang"] }.uniq
        @errors[:language] &&= result.empty?
        result
      end

      #
      # Parse scripts.
      #
      # @return [Array<String>] scripts
      #
      def script
        result = language.each_with_object([]) do |l, s|
          scr = lang_to_script l
          s << scr if scr && !s.include?(scr)
        end
        @errors[:script] &&= result.empty?
        result
      end

      #
      # Detect script.
      #
      # @param [String] lang language
      #
      # @return [String] script
      #
      def lang_to_script(lang)
        case lang
        when "en", "fr", "es" then "Latn"
        end
      end

      #
      # Parse titles.
      #
      # @return [Array<Relaton::Bib::Title>] titles
      #
      def title
        result = @pub["title"].reduce([]) do |acc, t|
          acc + Bib::Title.from_string(t["value"], t["lang"], lang_to_script(t["lang"]))
        end
        @errors[:title] &&= result.empty?
        result
      end

      def status
        result = begin
          code = HARMONIZED_STATUS.fetch(@pub["status"]) do
            raise ArgumentError,
                  "unknown Harmonized API status word: #{@pub["status"].inspect} - " \
                  "extend DataParser::HARMONIZED_STATUS"
          end
          Bib::Status.new(
            stage: Bib::Status::Stage.new(content: code[0]),
            substage: Bib::Status::Stage.new(content: code[1]),
          )
        end
        @errors[:status] &&= result.nil?
        result
      end

      def edition
        result = Bib::Edition.new content: @pub["edition"]
        @errors[:edition] &&= result.nil?
        result
      end

      #
      # Parse abstract.
      #
      # @return [Array<Relaton::Bib::LocalizedMarkedUpString>] abstract
      #
      def abstract
        result = Array(@pub["abstract"]).map do |a|
          Bib::Abstract.new(
            content: a["content"], language: a["lang"], script: lang_to_script(a["lang"]),
          )
        end
        @errors[:abstract] &&= result.empty?
        result
      end

      # @return [Array<Relaton::Bib::Copyright>] copyright
      def copyright # rubocop:disable Metrics/AbcSize
        from = @pub["reference"].match(/(?<=:)\d{4}/).to_s
        from = @pub["releaseDate"]&.match(/\d{4}/).to_s if from.empty?
        return [] if from.nil? || from.empty?

        abbreviation = @pub["reference"].match(/.*?(?=\s)/).to_s
        owner = abbreviation.split("/").map do |abbrev|
          name, url = ABBREVS[abbrev]
          orgname = Bib::TypedLocalizedString.new(content: name, language: "en", script: "Latn")
          abbrev = Bib::LocalizedString.new(content: abbrev, language: "en", script: "Latn")
          uri = Bib::Uri.new(content: url, type: "org")
          org = Bib::Organization.new(name: [orgname], abbreviation: abbrev, uri: [uri])
          Bib::ContributionInfo.new(organization: org)
        end
        result = [Bib::Copyright.new(owner: owner, from: from)]
        @errors[:copyright] &&= result.empty?
        result
      end

      #
      # Parse dates.
      #
      # @return [Array<Relaton::Bib::Date>] dates
      #
      def date
        result = {
          "published" => "publicationDate",
          "stable-until" => "stabilityDate",
          "confirmed" => "confirmationDate",
          "obsoleted" => "dateOfWithdrawal",
        }.reduce([]) do |a, (k, v)|
          next a unless @pub[v]

          a << Bib::Date.new(type: k, at: @pub[v])
        end
        @errors[:date] &&= result.empty?
        result
      end

      #
      # Parse contributors.
      #
      # @return [Array<Bib::Contributor>] contributors
      #
      def contributor
        contribs = @pub["reference"].sub(/\s.*/, "").split("/").map do |abbrev|
          name, url = ABBREVS[abbrev]
          orgname = Bib::TypedLocalizedString.new(content: name, language: "en", script: "Latn")
          abbr = Bib::LocalizedString.new(content: abbrev, language: "en", script: "Latn")
          uri = Bib::Uri.new(content: url, type: "org")
          org = Bib::Organization.new(name: [orgname], uri: [uri], abbreviation: abbr)
          role = Bib::Contributor::Role.new(type: "publisher")
          Bib::Contributor.new(organization: org, role: [role])
        end
        result = contribs + editorialgroup_contributors
        @errors[:contributor] &&= result.empty?
        result
      end

      #
      # Create contributors from editorial group (committee).
      #
      # @return [Array<Bib::Contributor>] editorial group contributors
      #
      def editorialgroup_contributors
        return [] unless @pub["committee"]

        wg = @pub["committee"]["reference"]
        number = wg.match(/\d+/)&.to_s
        orgname = Bib::TypedLocalizedString.new(content: "International Electrotechnical Commission",
                                                language: "en", script: "Latn")
        abbr = Bib::LocalizedString.new(content: "IEC", language: "en", script: "Latn")
        tcname = Bib::TypedLocalizedString.new(content: wg, language: "en", script: "Latn")
        identifiers = array(number).map { |n| Bib::OrganizationType::Identifier.new(content: n) }
        subdivision = Bib::Subdivision.new(
          type: "technical-committee",
          name: [tcname],
          identifier: identifiers,
        )
        org = Bib::Organization.new(name: [orgname], abbreviation: abbr, subdivision: [subdivision])
        desc = Bib::LocalizedMarkedUpString.new(content: "committee")
        role = Bib::Contributor::Role.new(type: "author", description: [desc])
        [Bib::Contributor.new(organization: org, role: [role])]
      end

      #
      # Parse links.
      #
      # @return [Array<Relaton::Bib::Uri>] links
      #
      def source
        url = "#{DOMAIN}/publication/#{urn_id}"
        l = [Bib::Uri.new(content: url, type: "src")]
        result = array(@pub["releaseItems"]).each_with_object(l) do |r, a|
          next unless r["type"] == "PREVIEW"

          url = "#{DOMAIN}/preview/#{r['contentRef']['fileName']}"
          a << Bib::Uri.new(content: url, type: "obp")
        end
        @errors[:source] &&= result.empty?
        result
      end

      #
      # Extract URN ID from URN.
      #
      # @return [String] URN ID
      #
      def urn_id
        @pub["urn"].split(":").last
      end

      #
      # Parse relation.
      #
      # @return [Array<Relaton::Bib::Relation>] relation
      #
      def relation
        result = fetch_relations
        @errors[:relation] &&= result.empty?
        result
      end

      #
      # Fetch relations from the webstore. Retry on network errors only.
      # A non-success response (the legacy endpoint now redirects to a 404
      # HTML page) or a malformed body gives no relations.
      #
      # @return [Array<Relaton::Bib::Relation>] relations
      #
      def fetch_relations # rubocop:disable Metrics/MethodLength
        try = 0
        begin
          uri = URI "#{DOMAIN}/webstore/webstore.nsf/AjaxRequestXML?Openagent&url=#{urn_id}"
          resp = Net::HTTP.get_response uri
        rescue StandardError => e
          try += 1
          try < 3 ? retry : raise(e)
        end
        return [] if resp.is_a?(Net::HTTPResponse) && !resp.is_a?(Net::HTTPSuccess)

        create_relations Moxml.parse(resp.body)
      rescue Moxml::ParseError => e
        Util.warn "Failed to parse relations for `#{urn_id}`: #{e.message.lines.first&.strip}"
        []
      end

      #
      # Create relations.
      #
      # @param [Moxml::Document] doc XML document
      #
      # @return [Array<Relaton::Bib::Relation>] relations
      #
      def create_relations(doc) # rubocop:disable Metrics/MethodLength
        doc.xpath('//ROW[STATUS[.!="PREPARING" and .!="PUBLISHED"]]')
          .map do |r|
          r_type = r.at_xpath("STATUS").text.downcase
          type = case r_type
                when "revised", "replaced" then "updates"
                when "withdrawn" then "obsoletes"
                else r_type
                end
          ref = r.at_xpath("FULL_NAME").text
          docid = Docidentifier.new(content: ref, type: "IEC", primary: true)
          bibitem = ItemData.new(formattedref: Bib::Formattedref.new(content: ref), docidentifier: [docid])
          Relation.new type: type, bibitem: bibitem
        end
      end

      def place
        [Bib::Place.new(city: "Geneva")]
      end

      def ext
        result = Ext.new(
          doctype: doctype,
          structuredidentifier: structuredidentifier,
          flavor: "iec",
          ics: ics,
          price_code: @pub.dig("priceInfo", "priceCode"),
          stagename: stagename,
        )
        @errors[:ext] &&= result.nil?
        result
      end

      # The Harmonized API's status word, kept beside the numeric stage
      # code it mapped to (relaton#519) - ext.stagename is where the IHO
      # and ISO flavors keep the SDO's own stage vocabulary too.
      def stagename
        word = @pub["status"]
        StageName.new(abbreviation: word, content: word) if word
      end

      #
      # Parse structured identifier.
      #
      # @return [Relaton::Iso::StructuredIdentifier] structured identifier
      #
      def structuredidentifier
        urn = @pub.dig("project", "urn")
        return unless urn

        result = begin
          pnum = Iso::ProjectNumber.new(content: urn.split(":").last)
          Iso::StructuredIdentifier.new(project_number: pnum, type: "IEC")
        end
        @errors[:structuredidentifier] &&= result.nil?
        result
      end

      #
      # Parse document type.
      #
      # @return [Relaton::Iec::Doctype] document type
      #
      # The API's `stdType` code is the abbreviation of the document type
      # (relaton-iec#61): `IS` is an `international-standard`, `TS` a
      # `technical-specification`. The content is the long name the relaton
      # doctype taxonomy uses; the code goes in the `abbreviation` attribute
      # Bib::Doctype carries for exactly this.
      #
      def doctype
        code = @pub["stdType"]
        type = DOCTYPES[code] || code.downcase
        result = Doctype.new content: type, abbreviation: code
        @errors[:doctype] &&= result.nil?
        result
      end

      #
      # Fetche ics.
      #
      # @return [Array<Relaton::Bib::ICS>] ics
      #
      def ics
        return [] unless @pub["classifications"]

        result = @pub["classifications"].select { |c| c["type"] == "ICS" }.map do |c|
          Bib::ICS.new(code: c["value"])
        end
        @errors[:ics] &&= result.empty?
        result
      end
    end
  end
end
