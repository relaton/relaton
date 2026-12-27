require_relative "../bib"
require_relative "../shareable"

module Relaton
  module Aia
    #
    # Maps one row of a NAS/NASM mailing onto {Relaton::Aia::ItemData}.
    #
    # A row is what the mailing states about one standard, in the column order
    # the memorandum prints them: the designation, the mailing date, the
    # revision, the status code, the project/custodian, whether a 3D model is
    # available, and the title. See docs/aia.md for the layout.
    #
    # No abstract is copied and no fetch date is stamped: a daily crawl must
    # leave an unchanged record byte for byte, and `Bibliography#fetch_doc`
    # sets `fetched` on reading.
    #
    class Parser
      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "Aerospace Industries Association of America, Inc.",
        "abbreviation" => "AIA",
        "uri" => "https://www.aia-aerospace.org/",
      }).freeze

      # The stage a mailing's status code stands for, as the memorandum's own
      # legend states it. A code the table does not name — a new revision or a
      # new standard, which is what most of a mailing carries — is published:
      # the mailing announces it, and nothing here says otherwise.
      STAGES = Relaton::Shareable.deep_freeze({
        "*" => "inactive-for-new-design",
        "X" => "cancelled",
        "R" => "reaffirmed",
        "S" => "stabilized",
      }).freeze

      # @param row [Hash] a mailing row: `designation`, `revision`, `title`,
      #   `date`, `status`, `project`, and the mailing's own `url`
      # @return [Relaton::Aia::ItemData]
      def self.parse(row)
        new(row).parse
      end

      # @param row [Hash] a mailing row
      def initialize(row)
        @row = row
        @designation = Designation.for(row["designation"], row["revision"])
      end

      # @return [Relaton::Aia::ItemData]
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
          status: status,
          ext: Bib::Ext.new(doctype: Bib::Doctype.new(content: @designation.doctype),
                            flavor: "aia"),
        )
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      private

      # @return [Array<Bib::TypedLocalizedString>]
      def titles
        title = @row["title"].to_s.strip.gsub(/\s+/, " ")
        return [] if title.empty?

        Bib::Title.from_string(title, "en", "Latn")
      end

      # The designation is the primary docidentifier; the project/custodian a
      # standard is developed under stays beside it, as the mailing prints it.
      #
      # @return [Array<Bib::Docidentifier>]
      def docidentifiers
        ids = [Bib::Docidentifier.new(type: @designation.docid_type,
                                      content: @designation.canonical, primary: true)]
        if (project = @row["project"].to_s.strip).match?(/\S/)
          ids << Bib::Docidentifier.new(type: "AIA-PROJECT", content: project)
        end
        ids
      end

      # The date the mailing was circulated: the memorandum's own date, which
      # is the only date a mailing states. It is a circulation to the committee
      # and not a publication date, so it is typed `circulated`.
      #
      # @return [Array<Bib::Date>]
      def dates
        date = @row["date"]
        return [] unless date

        [Bib::Date.new(type: "circulated", at: date.to_s)]
      end

      # The stage of the status code the row carries, `published` for a code
      # the legend names no other stage for. A row may carry two codes
      # (`R,S`: reaffirmed and stabilized); the first is the stage.
      #
      # @return [Bib::Status]
      def status
        code = @row["status"].to_s.split(",").first.to_s.strip
        stage = STAGES.fetch(code, "published")
        Bib::Status.new(stage: Bib::Status::Stage.new(content: stage))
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

      # The mailing the row was read from: the document's source is the
      # memorandum that announces it, since AIA publishes no per-standard page.
      #
      # @return [Array<Bib::Uri>]
      def sources
        [Bib::Uri.new(type: "src", content: @row["url"])]
      end
    end
  end
end
