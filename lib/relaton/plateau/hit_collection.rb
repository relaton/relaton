require_relative "hit"

module Relaton
  module Plateau
    class HitCollection < Relaton::Core::HitCollection
      ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-plateau/v2/".freeze

      # An edition suffix in either the canonical Japanese form (`第1.0版`) or the
      # legacy Latin form (`1.0`), stripped in #to_all_editions to derive the
      # edition-less family id from a relaton-bib docidentifier *string* (the
      # fetched document is not a pubid). Matching itself is done on pubid objects.
      # A Handbook volume label (`本編`, `本編＋付録`) follows the edition, and
      # goes with it.
      EDITION_SUFFIX = / (?:第[\d.]+版|\d+\.\d+)(?: 本編(?:＋付録)?)?$/

      # An edition-less reference selects every edition of the document with
      # pubid's subset match `pubid_ref === row`: the omitted edition matches
      # any value, and pubid declares `annex` strict for PLATEAU, so
      # `PLATEAU Handbook #03` does not reach `#03-1`. A reference with an
      # edition selects that one row with `==`. pubid also declares `volume`
      # strict, so the edition-less match compares each row without its
      # volume (`本編`, `本編＋付録`): every edition includes every volume.
      def find
        rows = if all_editions?
                 index.search(pubid_ref) { |row| pubid_ref === without_volume(row[:id]) }
               else
                 index.search(pubid_ref, exact: true)
               end
        @array = rows.map { |row| Hit.new(row, self) }
        self
      end

      def fetch_doc
        return unless any?

        all_editions? ? to_all_editions : first.item
      end

      def index
        @index ||= Relaton::Index.find_or_create(
          :plateau, pages_url: PAGES_URL,
          pubid_class: ::Pubid::Plateau::Identifier
        )
      end

      private

      # `#ref` (the raw query string, from Core::HitCollection) parsed into a
      # canonical Pubid::Plateau::Identifier (memoized). Canonical (`第1.0版`),
      # edition-less (`#00`), and legacy Latin (`#00 1.0`) references all
      # parse — pubid normalizes Latin input to the canonical id
      # (metanorma/pubid #269) — so search accepts both forms. An unrecognized
      # reference raises; like ISO and 3GPP we let it propagate — relaton-cli
      # rescues Pubid::Errors::Error. See docs/plateau.md.
      # Relaton::Db passes the reference already parsed (relaton#205).
      def pubid_ref
        @pubid_ref ||= ref.is_a?(String) ? ::Pubid::Plateau.parse(ref) : ref
      end

      # The row's identifier as an edition-less reference sees it. `#exclude`
      # returns a copy, so the cached index row is untouched. Only a Handbook
      # has a volume.
      def without_volume(id)
        id.respond_to?(:volume) && id.volume ? id.exclude(:volume) : id
      end

      # A reference with no edition (`PLATEAU Handbook #00`, or any Technical
      # Report — TRs carry no edition) asks for all editions of the document.
      def all_editions?
        pubid_ref.edition.nil?
      end

      def to_all_editions
        return first.item if size < 2

        bibitem = first.item
        relations = map do |h|
          Bib::Relation.new(type: "hasEdition", bibitem: h.item)
        end
        docid = bibitem.docidentifier.map do |d|
          Bib::Docidentifier.new(
            content: d.content.sub(EDITION_SUFFIX, ""), type: d.type, primary: d.primary
          )
        end
        ItemData.new(
          docidentifier: docid,
          docnumber: bibitem.docnumber.sub(EDITION_SUFFIX, ""),
          title: bibitem.title,
          contributor: bibitem.contributor,
          relation: relations
        )
      end
    end
  end
end
