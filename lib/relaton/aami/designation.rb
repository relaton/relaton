require_relative "../shareable"

module Relaton
  module Aami
    # An AAMI designation, as the deposit's title states it.
    #
    # AAMI deposits a publication's title as `<designation>; <title>` — the
    # designation exactly as AAMI prints it, co-publishers and all:
    # `AAMI TIR97:2019`, `ANSI/AAMI/ISO 14117:2019`,
    # `ANSI/AAMI/IEC TIR80001-2-2:2012`, `ANSI/AAMI/UL 2800-1-3:2022`. The DOI
    # carries only the ISBN a deposit is keyed by, so the title is the one place
    # the designation is stated.
    #
    # A title with no `;` is one of the guides and monographs AAMI sells beside
    # its standards: {Designation.from_work} answers nil for it, and the record
    # is not this dataset's document.
    class Designation
      # The separator between a deposit's designation and its title.
      SEPARATOR = ";".freeze

      # The document series AAMI publishes, by the token the designation
      # carries. Everything else — an adopted IEC or ISO standard, an `ST`
      # series standard, a joint `ANSI/AAMI/UL` code — is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze([
        [/\bTIR\d/, "technical-information-report"],
        [/\bCR\d/, "consensus-report"],
      ]).freeze

      # The edition year: `ST67:2019`, `TIR80001-2-2:2012`.
      DATED = /:(\d{4})/
      # The reaffirmation of an older edition: `27185:2012/(R)2017`.
      REAFFIRMED = %r{\(R\)(\d{4})}

      attr_reader :printed

      # @param work [Hash] a Crossref work
      # @return [Relaton::Aami::Designation, nil] nil when the title states none
      def self.from_work(work)
        from_title Array(work["title"]).first.to_s
      end

      # @param title [String, nil] a deposit's title
      # @return [Relaton::Aami::Designation, nil] nil for a title with no
      #   designation in front of its own
      def self.from_title(title)
        text = title.to_s.strip
        return unless text.include?(SEPARATOR)

        printed = text.split(SEPARATOR, 2).first.to_s.strip
        return if printed.empty?

        new(printed)
      end

      # @param printed [String] the printed designation, `AAMI TIR97:2019`
      def initialize(printed)
        @printed = printed
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        "AAMI"
      end

      # @return [String] the doctype content
      def doctype
        DOCTYPES.each { |pattern, doctype| return doctype if printed.match?(pattern) }
        "standard"
      end

      # The edition year the designation states: the year after the colon, never
      # the one a reaffirmation or an amendment names.
      #
      # @return [String, nil] the four-digit year
      def year
        printed[DATED, 1]
      end

      # @return [String, nil] the reaffirmation year, when the designation
      #   carries one
      def reaffirmation_year
        printed[REAFFIRMED, 1]
      end

      # The publication stage. A designation carrying a `/(R)<year>`
      # reaffirmation is the affirmed edition of an older publication; the
      # deposit holds no withdrawn marker, so everything else is published.
      #
      # @return [String] the stage content
      def stage
        reaffirmation_year ? "reaffirmed" : "published"
      end

      #
      # The designation parsed by `Pubid::Aami`.
      #
      # The grammar is the other half of this flavor and lands separately
      # (relaton/relaton#951); until it does, a parse answers nil and the record
      # is stored but unindexed — which is what a designation the grammar cannot
      # read does everywhere else in the fleet. Nothing else about the flavor
      # waits for it: the record, its dates, its doctype and its stage all come
      # off the printed designation.
      #
      # @return [Pubid::Aami::Identifier, nil] nil when the grammar is absent or
      #   cannot read the designation
      #
      def pubid
        @pubid ||= parse_pubid
      end

      private

      # @return [Pubid::Aami::Identifier, nil]
      def parse_pubid
        unless defined?(::Pubid::Aami)
          # Once per Ractor, not once per record: a crawl would otherwise log
          # the same missing grammar 300 times.
          Relaton::Context.current.fetch(:aami_pubid_missing) do
            Util.error "Pubid::Aami is not available: no AAMI record can be " \
                       "indexed until it lands (relaton/relaton#951)"
          end
          return nil
        end

        ::Pubid::Aami::Identifier.parse printed
      rescue ::Pubid::Errors::Error, ArgumentError, NameError
        nil
      end
    end
  end
end
