require_relative "../doi"
require_relative "../shareable"

module Relaton
  module Aami
    #
    # Maps a Crossref deposit onto {Relaton::Aami::ItemData}.
    #
    # The factual bibliographic metadata — the title, the dates, the ISBN/DOI
    # identifiers, the contributors, the relations a deposit states — comes from
    # `Relaton::Doi::Parser`, which reads a Crossref work for every flavor. This
    # class adds what is AAMI's own: the designation as the primary
    # docidentifier, the document series AAMI states in it, the publisher as a
    # contributor with its URI, and the stage a designation carries.
    #
    # No abstract is copied and no fetch date is stamped: a daily crawl must
    # leave an unchanged record byte for byte, and `Bibliography#fetch_doc` sets
    # `fetched` on reading.
    #
    class Parser
      # AAMI's place, as its publisher statement prints it. The deposit carries
      # no `publisher-location`, and `Relaton::Doi::Parser` would then spend a
      # Crossref lookup per record on it — a lookup that can only miss, because
      # a standard is not a book chapter with a container. The flavor knows the
      # place; stating it is both truer and cheaper.
      PLACE = "Arlington, VA".freeze

      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "Association for the Advancement of Medical Instrumentation",
        "abbreviation" => "AAMI",
        "uri" => "https://www.aami.org/",
      }).freeze

      # @param work [Hash] a Crossref work
      # @param designation [Relaton::Aami::Designation]
      # @return [Relaton::Aami::ItemData]
      def self.parse(work, designation)
        new(work, designation).parse
      end

      # @param work [Hash] a Crossref work
      # @param designation [Relaton::Aami::Designation]
      def initialize(work, designation)
        @work = work
        @designation = designation
      end

      # @return [Relaton::Aami::ItemData]
      def parse
        item = Relaton::Doi::Parser.parse(source)
        item.fetched = nil
        item.abstract = []
        item.id = @designation.printed.delete(" /").gsub(/\W/, "")
        # AAMI deposits a standard as a `book` — it sells it as one — so the
        # document's type is this dataset's, not the deposit's.
        item.type = "standard"
        item.docidentifier = identifiers(item)
        item.contributor = contributors(item)
        item.edition = edition
        item.status = status
        item.language = %w[en] if item.language.empty?
        item.script = %w[Latn] if item.script.empty?
        item.ext = Bib::Ext.new(doctype: Bib::Doctype.new(content: @designation.doctype),
                                flavor: "aami")
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      private

      # The work as the parser reads it: with AAMI's place stated where the
      # deposit leaves `publisher-location` out, and without the `has-part`
      # relations of a book deposit.
      #
      # A deposit's `has-part` names its own chapters and front matter
      # (`…9781570207259.ch1` is "Front matter (Title page, Copyright, …)"):
      # the internal structure of one publication, not related documents, and
      # each one would cost a Crossref lookup for a title no citation wants.
      # Every other relation type a deposit may state is kept.
      #
      # @return [Hash]
      def source
        work = @work["publisher-location"] ? @work : @work.merge("publisher-location" => PLACE)
        relations = (work["relation"] || {}).reject { |type, _| type == "has-part" }
        return work if relations.keys == work["relation"].to_h.keys

        relations.empty? ? work.except("relation") : work.merge("relation" => relations)
      end

      # The designation is the primary docidentifier; the ISBN a deposit is
      # keyed by and its DOI stay beside it.
      #
      # @return [Array<Bib::Docidentifier>]
      def identifiers(item)
        [Bib::Docidentifier.new(type: @designation.docid_type,
                               content: @designation.printed, primary: true),
         *item.docidentifier.map do |docid|
           Bib::Docidentifier.new(type: docid.type, content: docid.content)
         end]
      end

      # The designation's edition year. The deposit's own `published` date —
      # the day the ISBN was registered, which is more precise than a year and
      # can fall in the year before the designation's own — stays as it is, so
      # the edition is stated separately.
      #
      # @return [String, nil]
      def edition
        @designation.year
      end

      # The publisher is the flavor's own record, not Crossref's: the deposit
      # names AAMI without the abbreviation or the URI a citation needs, and
      # this class knows both. Crossref's own publisher contributor is dropped
      # so the publisher is stated once.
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

      # @return [Bib::Status]
      def status
        Bib::Status.new(stage: Bib::Status::Stage.new(content: @designation.stage))
      end
    end
  end
end
