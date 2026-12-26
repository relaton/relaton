require_relative "../bib"
require_relative "../shareable"

module Relaton
  module Asme
    #
    # Maps one ASME catalogue product and one of its editions onto
    # {Relaton::Asme::ItemData}.
    #
    # The catalogue record is a JSON object of the public products API
    # (`https://www.asme.org/api/products?productLine=Books&page=N`): the
    # product's designators, editions, languages, formats and page URL live
    # under `WebsiteProductGrouping`, and the title under `Title` and
    # `WebsiteProductGrouping.DocumentPageTitle`. One product carries every
    # edition it has sold — all of them are records: an edition is its own
    # document and names its neighbours through `hasSuccessor`/`successorOf`.
    #
    class Parser
      SITE = "https://www.asme.org".freeze

      # The publisher, as a contributing organization with its URI.
      PUBLISHER = Relaton::Shareable.deep_freeze({
        "name" => "American Society of Mechanical Engineers",
        "abbreviation" => "ASME",
        "uri" => "https://www.asme.org/",
      }).freeze

      # ASME's catalogue language codes, as the model's.
      LANGUAGES = Relaton::Shareable.deep_freeze({
        "EN" => "en", "EN-US" => "en", "ES" => "es", "PO-BR" => "pt-BR",
      }).freeze

      # @param product [Hash] one `results` entry of the products API
      # @param year [String] the edition the record is for (`Editions` entry)
      # @return [Relaton::Asme::ItemData]
      def self.parse(product, year)
        new(product, year).parse
      end

      # @param product [Hash] one `results` entry of the products API
      # @param year [String] the edition the record is for
      def initialize(product, year)
        @product = product
        @group = product["WebsiteProductGrouping"] || {}
        @year = year.to_s
      end

      # @return [Relaton::Asme::ItemData]
      def parse
        item = ItemData.new(
          id: designation.printed.delete(" /").gsub(/\W/, ""),
          type: "standard",
          title: titles,
          docidentifier: docidentifiers,
          date: dates,
          edition: @year,
          contributor: [publisher],
          language: languages,
          script: %w[Latn],
          source: sources,
          relation: relations,
          status: Bib::Status.new(
            stage: Bib::Status::Stage.new(content: "published"),
          ),
          ext: Bib::Ext.new(doctype: Bib::Doctype.new(content: designation.doctype),
                            flavor: "asme"),
        )
        Item.from_yaml Bib::Item.to_yaml(item)
      end

      # @return [Relaton::Asme::Designation]
      def designation
        @designation ||= Designation.for(
          Designation.primary_of(@group) || @product["ParentProductCode"], @year,
        )
      end

      private

      def titles
        title = @group["DocumentPageTitle"].to_s.strip
        title = @product["Title"].to_s.strip if title.empty?
        return [] if title.empty?

        Bib::Title.from_string(title, languages.first || "en", "Latn")
      end

      # The designation is the primary docidentifier; the product's SKU — the
      # key its product page is addressed by — stays beside it as `ASME-PRODUCT`.
      #
      # @return [Array<Bib::Docidentifier>]
      def docidentifiers
        ids = [Bib::Docidentifier.new(type: designation.docid_type,
                                      content: designation.canonical, primary: true)]
        if (code = @product["ProductCode"].to_s).match?(/\S/)
          ids << Bib::Docidentifier.new(type: "ASME-PRODUCT", content: code)
        end
        ids
      end

      # The edition year is the publication date the catalogue states: ASME
      # publishes an edition as its year and states no day.
      #
      # @return [Array<Bib::Date>]
      def dates
        [Bib::Date.new(type: "published", at: @year)]
      end

      # @return [Array<Bib::Contributor>]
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

      # @return [Array<String>] the model's language codes, `en` for a product
      #   the catalogue states no language for
      def languages
        mapped = Array(@group["Languages"]).map { |lang| LANGUAGES[lang.to_s.upcase] }.compact.uniq
        mapped.empty? ? %w[en] : mapped
      end

      # The product page, and the SKU as a product identifier.
      #
      # @return [Array<Bib::Uri>]
      def sources
        list = [Bib::Uri.new(type: "src", content: product_url)]
        if (code = @product["ProductCode"].to_s).match?(/\S/)
          list << Bib::Uri.new(type: "product_id", content: code)
        end
        list
      end

      # @return [String]
      def product_url
        "#{SITE}#{@product['ProductURL']}"
      end

      # The edition chain: the next edition that supersedes this one, and the
      # one this supersedes. ASME's `Editions` list is newest first and holds
      # every edition still on offer; adjacent entries are the chain.
      #
      # @return [Array<Bib::Relation>]
      def relations
        editions = Array(@group["Editions"]).map(&:to_s)
        index = editions.index(@year)
        return [] unless index

        relations = []
        if (newer = editions[index - 1]) && index.positive?
          relations << relation("hasSuccessor", newer)
        end
        if (older = editions[index + 1])
          relations << relation("successorOf", older)
        end
        relations
      end

      # @param type [String] the relation type
      # @param year [String] the related edition
      # @return [Bib::Relation]
      def relation(type, year)
        other = Designation.for(
          Designation.primary_of(@group) || @product["ParentProductCode"], year,
        )
        bib = ItemData.new(
          formattedref: Bib::Formattedref.new(content: other.canonical),
        )
        Bib::Relation.new(type: type, bibitem: bib)
      end
    end
  end
end
