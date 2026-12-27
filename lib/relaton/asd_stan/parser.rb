require_relative "../bib"
require_relative "../shareable"

module Relaton
  module AsdStan
    #
    # Maps one entry of an ASD-STAN listing page onto {Relaton::AsdStan::ItemData}.
    #
    # An entry is what the page states about one document: the designation it
    # prints, the document's own name, the file or page it links, and the date
    # its heading ends with where it states one (`20251118`). See
    # docs/asd-stan.md for the four listing pages and their shapes.
    #
    # No abstract is copied and no fetch date is stamped: a daily crawl must
    # leave an unchanged record byte for byte, and `Bibliography#fetch_doc`
    # sets `fetched` on reading.
    #
    class Parser
      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "ASD-STAN",
        "abbreviation" => "ASD-STAN",
        "uri" => "https://www.asd-europe.org/standards-specifications/",
      }).freeze

      # The S-Series specification sites publish one specification each, and
      # state its title as a sentence whose subject is the specification.
      SENTENCE = /\A\S+\s+is\s+/i.freeze

      # @param entry [Hash] a listing page entry: `designation`, `title`,
      #   `url`, and `date` where the page states one
      # @return [Relaton::AsdStan::ItemData]
      def self.parse(entry)
        new(entry).parse
      end

      # @param entry [Hash] a listing page entry
      def initialize(entry)
        @entry = entry
        @designation = Designation.for(entry["designation"])
      end

      # @return [Relaton::AsdStan::ItemData]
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
                            flavor: "asd_stan"),
        )
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      private

      # The document's own name, as the listing page states it. The S-Series
      # sites state a specification's title as a sentence about it
      # (`S1000D is an international specification …`): the subject is the
      # designation, so the sentence's predicate is the title.
      #
      # @return [Array<Bib::TypedLocalizedString>]
      def titles
        title = @entry["title"].to_s.strip.gsub(/\s+/, " ")
        if title.match?(SENTENCE)
          title = title.sub(SENTENCE, "").sub(/\A[a-z]/) { |first| first.upcase }
        end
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

      # The date the listing heading states: an eight-digit day the page ends a
      # document's heading with. A document whose heading states none — the
      # S-Series specifications and STE, whose sites state no publication
      # date — carries no date at all rather than an invented one.
      #
      # @return [Array<Bib::Date>]
      def dates
        date = @entry["date"]
        return [] unless date

        [Bib::Date.new(type: "published", at: date.to_s)]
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

      # The document's own file or page, and the listing page that names it.
      #
      # @return [Array<Bib::Uri>]
      def sources
        list = [Bib::Uri.new(type: "src", content: @entry["url"])]
        if (page = @entry["page"]).to_s.match?(/\S/)
          list << Bib::Uri.new(type: "citation", content: page)
        end
        list
      end
    end
  end
end
