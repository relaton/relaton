require_relative "../shareable"

module Relaton
  module AsdStan
    # An ASD-STAN designation, as a listing page states it.
    #
    # ASD-STAN prints the designations of its programmes in three shapes: the
    # S-Series specifications and Simplified Technical English print their own
    # token whole (`S1000D`, `SX000i`, `ASD-STE100`), and the Safety Management
    # System standard prints its token with a **space** and its issue after it
    # (`SM 0001 Issue C`, `SM 0001.01 Supplement …`). `Pubid::AsdStan` reads the
    # hyphenated spelling (`SM-0001 Issue C`), so {#for} joins the token and
    # leaves everything else as the page prints it.
    #
    # The issue a designation carries is the document's edition (`SM-0001
    # Issue C`, `ASD-STE100 Issue 9`, `S1000D Issue 6.0`), and a designation
    # with no issue names the specification as a whole.
    class Designation
      # The publisher token every ASD-STAN designation prints with, and the
      # spellings a listing page may state instead of it.
      PUBLISHER = "ASD-STAN".freeze

      # The Safety Management System standard's token, printed with a space.
      SM = /\A(SM)\s+(?=\d)/i

      # The document class a `Pubid::AsdStan` type key maps onto. A type the
      # table does not name is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "european-standard" => "european-standard",
        "proposed-european-standard" => "european-standard",
        "ips-specification" => "ips-specification",
        "simplified-technical-english" => "simplified-technical-english",
        "technical-report" => "technical-report",
        "safety-management-standard" => "safety-management-standard",
      }).freeze

      # The stage a type key maps onto. A proposed European standard is a draft
      # every other class is published: the listing pages carry no withdrawn or
      # superseded marker.
      STAGES = Relaton::Shareable.deep_freeze({
        "proposed-european-standard" => "draft",
      }).freeze

      attr_reader :printed

      # One designation, from a listing page's own spelling of it.
      #
      # @param text [String] `SM 0001 Issue C`, `S1000D`, `ASD-STE100`
      # @return [Relaton::AsdStan::Designation]
      def self.for(text)
        new(text.to_s.strip.sub(SM, '\1-'))
      end

      # @param printed [String] `SM-0001 Issue C`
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

      # @return [Pubid::AsdStan::Identifier, nil] nil when the grammar cannot
      #   read the designation
      def pubid
        @pubid ||= begin
          ::Pubid::AsdStan::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation as the identifier renders it where the grammar reads
      # one — the form a `Db` cache key parses back to, and what the index row
      # keys on — and the listing page's own printed form where it does not.
      #
      # @return [String]
      def canonical
        pubid&.to_s || printed
      end

      # The document class, read off the parsed identifier's own type key: the
      # programme a document belongs to is what ASD-STAN's designations state.
      #
      # @return [String] the doctype content
      def doctype
        DOCTYPES.fetch(type_key, "standard")
      end

      # @return [String] the stage content
      def stage
        STAGES.fetch(type_key, "published")
      end

      private

      # The serialized hash is string-keyed, and `_type` is the key the
      # published index row carries.
      #
      # @return [String, nil]
      def type_key
        pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:asdstan:")
      end
    end
  end
end
