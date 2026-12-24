# frozen_string_literal: true

module Relaton
  module Evs
    # Page of hit collection.
    class HitCollection < Relaton::Core::HitCollection
      DOMAIN = "https://www.evs.ee"

      def search
        @array = hits
        self
      end

      def agent
        @agent ||= Relaton::Core::HttpAgent.new.tap { |a| a.user_agent_alias = "Mac Safari" }
      end

      def select!(&block)
        @array.select!(&block)
        self
      end

      private

      #
      # The catalogue URL is the printed reference slugified
      # (`EVS-EN 18216:2026` -> /en/evs-en-18216-2026), so the search is a
      # direct probe: the product page exists iff the reference denotes a
      # published document. A miss redirects to /page-not-found, which is no
      # hit. A reference carrying the `et` language code probes the Estonian
      # locale, which serves the Estonian-language product.
      #
      # @return [Array<Relaton::Evs::Hit>]
      #
      def hits
        page = agent.get url
        return [] if page.uri.to_s.include? "page-not-found"

        [Hit.new({ code: code, url: page.uri.to_s }, self)]
      rescue Relaton::Core::HttpError
        []
      end

      def url
        "#{DOMAIN}/#{locale}/#{slug}"
      end

      def locale
        query_pubid&.language == "et" ? "et" : "en"
      end

      # The hit's code is the reference as queried, minus the "(all parts)"
      # marker: `Hit#pubid` parses it back, and the filter `query === hit.pubid`
      # needs the language code ON the hit for a language-carrying query to
      # match its own record. The slug derivation strips the language code
      # separately — the catalogue URL does not carry it.
      def code
        ref.to_s.sub(/\s+\(all parts\)\z/, "")
      end

      # The catalogue files the consolidated document ("main + amendment",
      # printed `…+A1:2024`) under its own product page, `…-consolidated`; the
      # supplement-only document (`…/A1:2024`) keeps the plain slug. Both
      # spellings slugify to the same characters, so without the suffix a
      # consolidated reference lands on the amendment's page and answers with
      # the amendment's designation.
      #
      # "Consolidated" is read from the identifier, never from the string: the
      # `+` supplement separator on the EVS identifier itself (a direct
      # international adoption carries its own supplements), or a `consolidates`
      # edge on the adopted European document (pubid#806 — an EN adoption of a
      # consolidated bundle keeps the supplement behind its `base` chain).
      #
      # @return [Boolean]
      def consolidated?
        id = query_pubid
        return false unless id

        return true if [id.amd_separator, id.cor_separator].include? "+"

        id.base.respond_to?(:relations) &&
          id.base.relations.any? do |relation|
            relation.type == Pubid::Components::Relation::CONSOLIDATES
          end
      end

      # The slug derivation, written without an unbounded quantifier ahead of a
      # failing alternative: the reference is caller-supplied, so a backtracking
      # `\s+(et-en|et|en)\z` over a long run of spaces (CodeQL
      # `polynomial-redos`) is quadratic. The language code is matched behind a
      # one-character lookbehind instead, and the trim of the dashes the
      # separator collapse leaves at either end is a string operation — the
      # collapse already reduced each run to a single dash.
      def slug
        slug = code.sub(/(?<=\s)(?:et-en|et|en)\z/, "")
                    .rstrip.downcase.gsub(/[^a-z0-9]+/, "-")
                    .delete_prefix("-").delete_suffix("-")
        consolidated? ? "#{slug}-consolidated" : slug
      end

      def query_pubid
        Bibliography.parse code
      rescue StandardError
        nil
      end
    end
  end
end
