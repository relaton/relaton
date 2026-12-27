require_relative "../shareable"

module Relaton
  module Aia
    # An AIA designation, as a NAS/NASM mailing states it.
    #
    # The mailings print the designations of four AIA series in one column —
    # the part standards (`NAS1032`, `NASM45938/3`), the military standards
    # (`MS24665`) and the metric `NAM` series beside them — with the revision
    # in a column of its own. A row's printed designation is the two joined:
    # `NAS1032 Rev 8`, which `Pubid::Aia` reads whole and renders as it reads
    # it, so a row's own spelling is the canonical form.
    #
    # A row may name a **range** of standards (`NAS1121-NAS1128`): the grammar
    # reads the joined range as one identifier, so the record is one document
    # naming the range, exactly as the mailing lists it.
    class Designation
      # The publisher token every AIA designation's docidentifier carries.
      PUBLISHER = "AIA".freeze

      # The revision a mailing states, joined to its designation.
      REVISION = "Rev".freeze

      # The document class a `Pubid::Aia` type key maps onto. A type the table
      # does not name — a part standard, a specification — is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "military-standard" => "military-standard",
        "report" => "report",
      }).freeze

      attr_reader :printed

      # One designation, from a mailing row's designation and its revision.
      #
      # @param designation [String] the row's designation column, `NAS1032`
      # @param revision [String, nil] the row's revision column, `8`
      # @return [Relaton::Aia::Designation]
      def self.for(designation, revision = nil)
        printed = designation.to_s.strip
        printed = "#{printed} #{REVISION} #{revision}" if revision.to_s.match?(/\A\w/)
        new(printed)
      end

      # @param printed [String] `NAS1032 Rev 8`
      def initialize(printed)
        @printed = printed
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        PUBLISHER
      end

      # @return [Pubid::Aia::Identifier, nil] nil when the grammar cannot read
      #   the designation
      def pubid
        @pubid ||= begin
          ::Pubid::Aia::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation as the identifier renders it where the grammar reads
      # one — the form a `Db` cache key parses back to, and what the index row
      # keys on — and the mailing's own printed form where it does not.
      #
      # @return [String]
      def canonical
        pubid&.to_s || printed
      end

      # The document class, read off the parsed identifier's own type key: AIA
      # publishes a part standard and a military standard under different
      # tokens, and `Pubid::Aia` keeps them apart.
      #
      # @return [String] the doctype content
      def doctype
        DOCTYPES.fetch(type_key, "standard")
      end

      private

      # The serialized hash is string-keyed, and `_type` is the key the
      # published index row carries.
      #
      # @return [String, nil]
      def type_key
        pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:aia:")
      end
    end
  end
end
