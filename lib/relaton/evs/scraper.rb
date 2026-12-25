# frozen_string_literal: true

require_relative "../context"

module Relaton
  module Evs
    # Scraper.
    module Scraper
      # The catalogue renders a product page per locale: the English page for
      # an `en` or language-less reference, the Estonian page for an `et` /
      # `et-en` one. The markup is identical; only these two group labels are
      # translated, so both spellings are matched.
      VALID_FROM_LABELS = ["Valid from", "Kehtiv alates"].freeze
      BASE_DOCUMENTS_LABELS = ["Base Documents", "Alusdokumendid"].freeze

      class << self
        # Parse page.
        # @param hit [Relaton::Evs::Hit]
        # @return [Relaton::Evs::ItemData]
        def parse_page(hit)
          parse_doc(
            hit.hit_collection.agent.get(hit.hit[:url]),
            code: hit.hit[:code],
            url: hit.hit[:url],
          )
        end

        # Parses an already-fetched product page. The data crawler
        # (relaton-data-evs) enumerates the shop's sitemap and calls this
        # with the page it already requested, so each page is fetched once.
        # `code` is the printed identifier the page is parsed as; it
        # defaults to the page's own heading, which is what `fetch_docid`
        # reads anyway. An unparseable code yields no id (the Hit#pubid
        # semantics), never a raise.
        #
        # @param doc [Relaton::Core::HttpPage] a product page
        # @param code [String, nil] the printed reference
        # @param url [String, nil] the page URL recorded as the source
        # @return [Relaton::Evs::ItemData]
        def parse_doc(doc, code: nil, url: nil)
          code ||= doc.at_xpath("//h1")&.text&.strip
          id = parse_id(code)
          lang = id&.language == "et" ? "et" : "en"
          date = fetch_date(doc)

          ItemData.new(
            fetched: Date.today.to_s,
            type: "standard",
            docidentifier: fetch_docid(doc),
            language: [lang],
            script: ["Latn"],
            title: fetch_titles(doc, lang),
            date: date ? [date] : [],
            contributor: fetch_contributors,
            abstract: fetch_abstract(doc, lang),
            copyright: fetch_copyright(doc, id),
            source: fetch_source(url || doc.uri.to_s),
            relation: fetch_relations(doc),
            place: [Bib::Place.new(city: "Tallinn")],
            ext: fetch_ext(doc, id)
          )
        end

        private

        # @param code [String, nil] a printed reference
        # @return [Pubid::Evs::Identifier, nil]
        def parse_id(code)
          return unless code

          Bibliography.parse code
        rescue StandardError
          nil
        end

        # @param doc [Relaton::Core::HttpPage]
        # @return [Array<Relaton::Evs::Docidentifier>]
        def fetch_docid(doc)
          code = doc.at_xpath("//h1")&.text&.strip
          return [] unless code

          [Docidentifier.new(type: "EVS", content: code, primary: true)]
        end

        # @param doc [Relaton::Core::HttpPage]
        # @param lang [String]
        # @return [Array<Relaton::Bib::Title>]
        def fetch_titles(doc, lang)
          title = doc.at_xpath("//h2[contains(@class,'product-title')]")&.text&.strip
          return [] unless title

          # `from_string` splits on " - " into intro/main and returns an Array.
          Bib::Title.from_string(title, lang, "Latn")
        end

        # The "Valid from" badge is the date the document entered into force.
        # The Estonian locale (`et`/`et-en` queries) renders the same badge
        # with the Estonian label, so both are matched — the badge's class and
        # date format are identical, only the label text is translated.
        #
        # @param doc [Relaton::Core::HttpPage]
        # @return [Relaton::Bib::Date, nil]
        def fetch_date(doc)
          badge = doc.at_xpath(
            "//div[contains(@class,'product-info-badge')]" \
            "[#{VALID_FROM_LABELS.map { |l| "contains(., '#{l}')" }.join(" or ")}]",
          )
          return unless badge

          d = badge.text.match(/(\d{2})\.(\d{2})\.(\d{4})/)
          return unless d

          Bib::Date.new(type: "published", at: "#{d[3]}-#{d[2]}-#{d[1]}")
        end

        # @return [Array<Relaton::Bib::Contributor>]
        def fetch_contributors
          role = Bib::Contributor::Role.new(type: "publisher")
          [Bib::Contributor.new(role: [role], organization: evs_org)]
        end

        # @param doc [Relaton::Core::HttpPage]
        # @param lang [String]
        # @return [Array<Relaton::Bib::Abstract>]
        def fetch_abstract(doc, lang)
          scope = doc.at_xpath("//div[@id='tab-1']")&.text&.strip
          return [] unless scope

          [Bib::Abstract.new(content: scope, language: lang, script: "Latn")]
        end

        # @param doc [Relaton::Core::HttpPage]
        # @param id [Pubid::Evs::Identifier, nil]
        # @return [Array<Bib::Copyright>]
        def fetch_copyright(doc, id)
          from = id&.root&.year&.to_s
          from ||= fetch_date(doc)&.at&.to_s&.slice(0, 4)
          return [] unless from

          owner = Bib::ContributionInfo.new(organization: evs_org)
          [Bib::Copyright.new(owner: [owner], from: from)]
        end

        # @param url [String]
        # @return [Array<Relaton::Bib::Uri>]
        def fetch_source(url)
          [Bib::Uri.new(type: "src", content: url)]
        end

        # The "Base Documents" group names the documents this record adopts:
        # the European document for a national adoption (`EN 18216:2026`), the
        # international document for a direct adoption. A double adoption
        # lists both in one text node ("ISO 14001:2026; EN ISO 14001:2026"),
        # so the pieces split on the semicolon. Each becomes an `adoptedFrom`
        # relation. The Estonian locale renders the group heading in Estonian
        # ("Alusdokumendid"), so both labels are matched.
        #
        # @param doc [Relaton::Core::HttpPage]
        # @return [Array<Relaton::Bib::Relation>]
        def fetch_relations(doc)
          group = doc.at_xpath(
            "//div[contains(@class,'product-ics-group')]" \
            "[div[contains(@class,'bold')]" \
            "[#{BASE_DOCUMENTS_LABELS.map { |l| "contains(., '#{l}')" }.join(" or ")}]]",
          )
          return [] unless group

          bases(group).map do |base|
            Bib::Relation.new(
              type: "adoptedFrom",
              bibitem: ItemData.new(
                formattedref: Bib::Formattedref.new(content: base),
                type: "standard",
              ),
            )
          end
        end

        def bases(group)
          group.xpath("./a | ./text()").map(&:text)
               .flat_map { |t| t.split(";") }.map(&:strip)
               .reject(&:empty?).uniq
        end

        # @param doc [Relaton::Core::HttpPage]
        # @return [Array<Relaton::Bib::ICS>]
        def fetch_ics(doc)
          doc.xpath(
            "//div[contains(@class,'product-group-heading')][contains(., 'ICS')]",
          ).each_with_object([]) do |heading, acc|
            heading.parent.xpath("./a").each do |a|
              code = a.text.strip[/^[\d.]+/]
              next if code.nil? || acc.any? { |ics| ics.code == code }

              isoics = Isoics.fetch code
              acc << Bib::ICS.new(code: code, text: isoics.description)
            end
          end
        end

        # @param doc [Relaton::Core::HttpPage]
        # @param hit [Relaton::Evs::Hit]
        # @return [Relaton::Evs::Ext]
        def fetch_ext(doc, id)
          Ext.new(
            doctype: fetch_doctype(id),
            flavor: "evs",
            ics: fetch_ics(doc),
            structuredidentifier: fetch_structuredid(id),
          )
        end

        # The shared ext grammar requires a doctype. The TS and TR faces of a
        # plain Estonian standard map to their document types; every other
        # form is a standard.
        #
        # @param id [Pubid::Evs::Identifier, nil]
        # @return [Relaton::Bib::Doctype]
        def fetch_doctype(id)
          evs_type = id&.evs_type if id&.respond_to?(:evs_type)
          case evs_type
          when "TS" then Bib::Doctype.new(content: "technical-specification")
          when "TR" then Bib::Doctype.new(content: "technical-report")
          else Bib::Doctype.new(content: "standard")
          end
        end

        # `#root` is the accessor that answers for every form: a national
        # adoption keeps the origin standard's number and part behind its
        # `base` chain.
        #
        # @param id [Pubid::Evs::Identifier, nil]
        # @return [Relaton::Evs::StructuredIdentifier]
        def fetch_structuredid(id)
          root = id&.root
          StructuredIdentifier.new(
            docnumber: root&.number&.to_s,
            partnumber: root&.part.to_s,
            agency: ["EVS"],
          )
        end

        # The EVS publisher, this Ractor's own copy (docs/ractor.md): a module
        # ivar raises Ractor::IsolationError in a worker, and an
        # Organization is not a shareable value.
        #
        # @return [Relaton::Bib::Organization]
        def evs_org
          Relaton::Context.current.fetch(:evs_scraper_org) do
            name = Bib::TypedLocalizedString.new(
              content: "Eesti Standardimis- ja Akrediteerimiskeskus",
            )
            abbr = Bib::TypedLocalizedString.new(content: "EVS")
            uri = Bib::Uri.new(content: "https://www.evs.ee")
            Bib::Organization.new(name: [name], abbreviation: abbr, uri: [uri])
          end
        end

        # Drop this Ractor's copy of the publisher (the spec seam).
        def reset!
          Relaton::Context.current.reset(:evs_scraper_org)
        end
      end
    end
  end
end
