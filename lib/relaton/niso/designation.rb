module Relaton
  module Niso
    # A NISO designation derived from a Crossref deposit.
    #
    # NISO deposits under prefix `10.3789` in three shapes:
    #
    # * `10.3789/niso-rp-30-2020` — the NISO Recommended Practice series;
    # * `10.3789/niso-rp-2005-02` — the 2005-2006 series, year first;
    # * `10.3789/ansi.niso.z39.88-2004r2010` — a joint ANSI/NISO designation.
    #
    # The DOI suffix gives the NISO series code reliably even when Crossref's
    # title omits it (the JATS4R recommendations are titled without the RP
    # number). For a joint ANSI/NISO designation the title's leading element
    # is preferred, because it carries co-publishers the DOI normalizes away
    # (`ANSI/NISO/LBC Z39.78-2000 (R2018)`).
    class Designation
      DOI_PREFIX = "10.3789/".freeze

      NISO_NUMBER_YEAR = /\Aniso-(rp|tr)-(\d{1,2})-(\d{4})\z/i
      NISO_YEAR_NUMBER = /\Aniso-(rp|tr)-(\d{4})-(\d{1,2})\z/i
      ANSI_NISO_TITLE = /
        \A(
          ANSI\/NISO(?:\/[A-Z]+)*\s+
          Z\d+(?:\.\d+)*(?:-\d+)?(?:-\d{4})?(?:\s+\([RS]\d{4}\))?
        )
      /x
      NISO_TITLE = /\A(NISO\s+(?:RP|TR)-\d+(?:-\d+)?)/

      attr_reader :printed, :kind

      # @param doi [String, nil]
      # @param title [String, nil]
      # @return [Relaton::Niso::Designation, nil]
      def self.from_work(work)
        from_parts work["DOI"], Array(work["title"]).first
      end

      def self.from_parts(doi, title)
        suffix = doi.to_s.strip.sub(/\A#{Regexp.escape DOI_PREFIX}/i, "")
        return if suffix == doi.to_s.strip

        title = title.to_s.strip
        if (match = ANSI_NISO_TITLE.match(title))
          new(match[1], :ansi)
        elsif (text = niso_from_slug(suffix))
          new(text, :niso)
        elsif (match = NISO_TITLE.match(title))
          new(match[1], :niso)
        end
      end

      def self.niso_from_slug(suffix)
        if (match = NISO_NUMBER_YEAR.match(suffix))
          "NISO #{match[1].upcase}-#{match[2]}-#{match[3]}"
        elsif (match = NISO_YEAR_NUMBER.match(suffix))
          "NISO #{match[1].upcase}-#{match[2]}-#{match[3]}"
        end
      end

      def initialize(printed, kind)
        @printed = printed
        @kind = kind
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        kind == :ansi ? "ANSI/NISO" : "NISO"
      end

      # @return [Pubid::Niso::Identifier, Pubid::Ansi::Identifier, nil]
      def pubid
        return @pubid if defined? @pubid

        @pubid = begin
          if kind == :ansi
            ::Pubid::Ansi::Identifier.parse printed
          else
            ::Pubid::Niso::Identifier.parse printed
          end
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end
    end
  end
end
