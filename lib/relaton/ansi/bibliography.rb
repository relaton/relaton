require_relative "../shareable"

module Relaton
  module Ansi
    # ANSI's lookup. ANSI publishes no machine-readable catalogue
    # (webstore.ansi.org answers a script with a challenge), so there is no
    # index and no data repo: the flavour holds a small set of curated
    # records in `data/ansi/`, sourced from the official ANSI Webstore page
    # archived by the Internet Archive. Any designation without a record
    # answers nil, and `Db` then asks the co-publishers' flavours
    # (`Processor#copublishers`), which hold the rest of the ANSI-designated
    # documents.
    module Bibliography
      DATA_DIR = Relaton::Shareable.deep_freeze(File.expand_path("../../../data/ansi", __dir__))

      module_function

      # @param code [String, Pubid::Ansi::Identifier]
      # @param date [String, nil] year
      # @param _opts [Hash]
      # @return [Relaton::Bib::ItemData, nil]
      def get(code, date, _opts = {})
        pubid = parse_ref code
        pubid and record_for pubid, date
      end

      # @return [Array<Relaton::Bib::ItemData>] the curated records
      def records
        Dir[File.join(DATA_DIR, "*.yaml")].sort.map do |path|
          Relaton::Bib::Item.from_yaml File.read(path, encoding: "UTF-8")
        end
      end

      def record_for(query, date)
        wanted_year = date || query.year
        records.find do |item|
          row = pubid_of item
          row && query === row &&
            (wanted_year.nil? || row.year.to_s == wanted_year.to_s)
        end
      end

      def parse_ref(code)
        return code if code.is_a? ::Pubid::Ansi::Identifier

        ::Pubid::Ansi::Identifier.parse code
      rescue ArgumentError, ::Pubid::Errors::Error
        nil
      end

      def pubid_of(item)
        did = item.docidentifier.detect { |d| d.type == "ANSI" } ||
              item.docidentifier.first
        did and ::Pubid::Ansi::Identifier.parse did.content
      rescue ArgumentError, ::Pubid::Errors::Error
        nil
      end
    end
  end
end
