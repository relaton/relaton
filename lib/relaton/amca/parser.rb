require_relative "../bib"
require_relative "../shareable"

module Relaton
  module Amca
    #
    # Maps one AMCA document page onto {Relaton::Amca::ItemData}.
    #
    # An entry is what a document's own page states: the designation and title
    # in its heading, and the page's address. The edition year is the one the
    # designation states — AMCA publishes an edition as its year and states no
    # day. See docs/amca.md.
    #
    # No abstract is copied and no fetch date is stamped: a daily crawl must
    # leave an unchanged record byte for byte, and `Bibliography#fetch_doc`
    # sets `fetched` on reading.
    #
    class Parser
      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "Air Movement and Control Association International, Inc.",
        "abbreviation" => "AMCA",
        "uri" => "https://www.amca.org/",
      }).freeze

      # @param entry [Hash] a document page entry: `designation`, `title`,
      #   `url`
      # @return [Relaton::Amca::ItemData]
      def self.parse(entry)
        new(entry).parse
      end

      # @param entry [Hash] a document page entry
      def initialize(entry)
        @entry = entry
        @designation = Designation.for(entry["designation"])
      end

      # @return [Relaton::Amca::ItemData]
      def parse
        item = ItemData.new(
          id: @designation.canonical.delete(" /").gsub(/\W/, ""),
          type: "standard",
          title: titles,
          docidentifier: docidentifiers,
          date: dates,
          contributor: [publisher],
          language: %w[en],
          script: %w[Latn],
          source: sources,
          status: Bib::Status.new(
            stage: Bib::Status::Stage.new(content: @designation.stage),
          ),
          ext: Bib::Ext.new(doctype: Bib::Doctype.new(content: @designation.doctype),
                            flavor: "amca"),
        )
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      private

      # @return [Array<Bib::TypedLocalizedString>]
      def titles
        title = @entry["title"].to_s.strip.gsub(/\s+/, " ")
        return [] if title.empty?

        Bib::Title.from_string(title, "en", "Latn")
      end

      # The designation is the primary docidentifier, in the canonical form the
      # grammar renders where it reads one.
      #
      # @return [Array<Bib::Docidentifier>]
      def docidentifiers
        [Bib::Docidentifier.new(type: @designation.docid_type,
                                content: @designation.canonical, primary: true)]
      end

      # The edition year the designation states, as the publication date.
      #
      # @return [Array<Bib::Date>]
      def dates
        year = @designation.year
        return [] unless year

        [Bib::Date.new(type: "published", at: year)]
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

      # @return [Array<Bib::Uri>] the document's own page
      def sources
        [Bib::Uri.new(type: "src", content: @entry["url"])]
      end
    end
  end
end
