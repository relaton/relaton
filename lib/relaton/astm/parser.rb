require_relative "../doi"
require_relative "../shareable"

module Relaton
  module Astm
    #
    # Maps a Crossref deposit onto {Relaton::Astm::ItemData}.
    #
    # The factual bibliographic metadata — the title, the dates, the ISBN/ISSN
    # identifiers, the contributors, the relations — comes from
    # `Relaton::Doi::Parser`, which reads a Crossref work for every flavor. This
    # class adds what is ASTM's own: the designation as the primary
    # docidentifier, the document class ASTM states in its titles, the
    # publisher as a contributor with its URI, and the stage a designation
    # carries.
    #
    # No abstract is copied and no fetch date is stamped: a daily crawl must
    # leave an unchanged record byte for byte, and `Bibliography#fetch_doc`
    # sets `fetched` on reading.
    #
    class Parser
      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "ASTM International",
        "abbreviation" => "ASTM",
        "uri" => "https://www.astm.org/",
      }).freeze

      # The document class ASTM states at the head of a standard's title, and
      # the doctype it maps onto. Everything else — a test method, a
      # specification, a practice, a classification, terminology — is a
      # standard, which is what the deposit says of every work it holds.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        /\AGuide\b/ => "guide",
        /\ATechnical Report\b/ => "technical-report",
        /\AResearch Report\b/ => "technical-report",
        /\AData Series\b/ => "technical-report",
      }).freeze

      # @return [Relaton::Astm::ItemData]
      def self.parse(work, designation = Designation.from_work(work))
        new(work, designation).parse
      end

      # @param work [Hash] a Crossref work
      # @param designation [Relaton::Astm::Designation]
      def initialize(work, designation)
        @work = work
        @designation = designation
      end

      # @return [Relaton::Astm::ItemData]
      def parse
        item = Relaton::Doi::Parser.parse(@work)
        item.fetched = nil
        item.abstract = []
        item.id = @designation.printed.delete(" /").gsub(/\W/, "")
        item.docidentifier = identifiers(item)
        item.date = dates(item)
        item.contributor = contributors(item)
        item.status = status
        item.language = %w[en] if item.language.empty?
        item.script = %w[Latn] if item.script.empty?
        item.ext = Bib::Ext.new(doctype: Bib::Doctype.new(content: doctype),
                                flavor: "astm")
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      private

      # The designation is the primary docidentifier; the DOI and the ISBN the
      # deposit carries stay beside it.
      #
      # @return [Array<Bib::Docidentifier>]
      def identifiers(item)
        [Bib::Docidentifier.new(type: @designation.docid_type,
                                content: @designation.printed, primary: true),
         *item.docidentifier.map do |docid|
           Bib::Docidentifier.new(type: docid.type, content: docid.content)
         end]
      end

      # Crossref holds no publication date for a standard (`issued` is empty),
      # so the designation's own year is the edition's date: the deposit's
      # `created` date is when the DOI was registered, not when the standard
      # published.
      #
      # @return [Array<Bib::Date>]
      def dates(item)
        return item.date if item.date.any? { |date| date.type == "published" }
        return item.date unless @designation.year

        [Bib::Date.new(type: "published", at: @designation.year.to_s), *item.date]
      end

      # The publisher is the flavor's own record, not Crossref's: the deposit
      # names ASTM without the abbreviation or the URI a citation needs, and
      # this class knows both. Crossref's own publisher contributor is dropped
      # so the publisher is stated once; every other contributor — an author,
      # an editor — stays as the deposit has it.
      #
      # @return [Array<Bib::Contributor>]
      def contributors(item)
        [*item.contributor.reject { |contrib| publisher_role?(contrib) }, publisher]
      end

      # @param contrib [Bib::Contributor]
      # @return [Boolean] every role the contributor holds is a publisher's
      def publisher_role?(contrib)
        roles = contrib.role.to_a
        !roles.empty? && roles.all? { |role| role.type == "publisher" }
      end

      # @return [Bib::Contributor]
      def publisher
        Bib::Contributor.new(
          organization: Bib::Organization.new(
            name: [Bib::TypedLocalizedString.new(
              content: PUBLISHER["name"], language: "en", script: "Latn",
            )],
            abbreviation: Bib::LocalizedString.new(content: PUBLISHER["abbreviation"]),
            identifier: [Bib::OrganizationType::Identifier.new(
              type: "uri", content: PUBLISHER["uri"],
            )],
          ),
          role: [Bib::Contributor::Role.new(type: "publisher")],
        )
      end

      # @return [Bib::Status, nil]
      def status
        Bib::Status.new(stage: Bib::Status::Stage.new(content: @designation.stage))
      end

      # The document class of the title's head, `standard` for a title that
      # states none of the mapped ones.
      #
      # @return [String]
      def doctype
        title = Array(@work["title"]).first.to_s
        DOCTYPES.each { |pattern, doctype| return doctype if title.match?(pattern) }
        "standard"
      end
    end
  end
end
