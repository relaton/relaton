# frozen_string_literal: true

module Relaton
  module Nema
    # A NEMA designation as the NEMA Standards Store prints it: the product's
    # subtitle. The store prints it in several shapes — "NEMA MG 10070-2026",
    # the space form "ANSI NEMA MW 01000-2025", "ANSI/NEMA C78.377-2017
    # (R2024)" and the co-published "ANSI/ASHRAE/NEMA Standard 201-2016
    # (RA2020)" — and a few store entries carry no designation grammar can
    # read.
    #
    # The printed text is kept exactly as the store states it; the pubid is
    # the grammar's reading of it, nil where the grammar cannot read it.
    class Designation
      DOCID_TYPE = "NEMA".freeze

      attr_reader :printed

      # @param printed [String] the designation as the store states it
      def initialize(printed)
        @printed = printed.to_s.strip
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type the designation prints as
      def docid_type
        DOCID_TYPE
      end

      # @return [Pubid::Nema::Identifier, nil] nil when the grammar cannot
      #   read the designation
      def pubid
        return @pubid if defined? @pubid

        @pubid = parse_pubid
      end

      private

      def parse_pubid
        ::Pubid::Nema::Identifier.parse printed
      rescue ::Pubid::Errors::Error, ArgumentError
        nil
      end
    end
  end
end
