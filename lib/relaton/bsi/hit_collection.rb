# frozen_string_literal: true

require "algolia"
require_relative "hit"

module Relaton::Bsi
  # Page of hit collection.
  class HitCollection < Relaton::Core::HitCollection
    DOMAIN = "https://shop.bsigroup.com"

    # The storefront decorates a shop publication's product code with an `SPC-`
    # prefix (`SPC-BS EN ISO 13485 Expert Commentary`, since December 2026). It
    # is not part of the designation and pubid cannot read it, so the hit's
    # code must lose it or the filter drops the document (relaton-bsi#22).
    PRODUCT_CODE_PREFIX = /\ASPC\s?-\s?/.freeze

    # The designator suffixes the catalogue prints and that are not part of the
    # designation either: LOOSELEAF, the A5 LAMINATED binding, the technical-
    # change marker.
    DESIGNATOR_SUFFIX = /\s?(?:LOOSELEAF|\(A5 LAMINATED\)|-\s?TC$)/.freeze

    #
    # Initialize a new HitCollection object and perform search.
    #
    # @param ref [String] reference
    # @param year [String] year
    #
    # @return [Relaton::Bsi::HitCollection] hit collection
    #
    def self.search(ref, year = nil)
      new(ref, year).search
    end

    #
    # Perform search.
    # @return [self] hit collection
    def search
      resp = algolia_index.search ref # , facetFilters: "product_type:standard"
      @array = create_hits resp[:hits]
      self
    end

    #
    # Algolia index.
    #
    # @return [Algolia::Search::Index] Algolia index
    #

    def algolia_index
      @algolia_index ||= begin
        config = Algolia::Search::Config.new(
          application_id: "575YE157G9",
          api_key: "a057b4e74099445df2eddb7940828a10",
        )
        client = Algolia::Search::Client.new config, logger: ::Logger.new($stderr)
        client.init_index "shopify_products"
      end
    end

    #
    # Filter the search results for a BSI standard.
    #
    # @param [Pubid::Bsi::Identifier] query the parsed query reference
    #
    # @return [self] filtered search results
    #
    def filter_hits!(query)
      hits = filter query
      hits = filter query, skip_rest: true if hits.empty?
      hits = filter query, drop_amd: true if hits.empty?
      @array = hits
      self
    end

    private

    #
    # Create hits from search results.
    #
    # @param hits [Array<Hash>] search results
    #
    # @return [Array<Relaton::Bsi::Hit>] hits
    #
    def create_hits(hits) # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
      hits.each_with_object([]) do |h, obj|
        next unless h[:meta][:global][:publishedDate]

        code = h[:meta][:global][:primaryDesignator]
        code = code.is_a?(Array) ? code.first : code
        code.sub!(PRODUCT_CODE_PREFIX, "")
        code.sub!(DESIGNATOR_SUFFIX, "")
        obj << Hit.new(
          {
            code: code,
            title: h[:title],
            url: h[:handle],
            date: h[:meta][:global][:publishedDate],
            publisher: h[:meta][:global][:publisher],
            status: h[:meta][:global][:status],
            ics: h[:meta][:global][:icsCodesAlgoliaStringArray],
            doctype: h[:product_type],
          }, self
        )
      end.sort_by { |h| h.hit[:date] }.reverse
    end

    #
    # Select hits that match the query reference.
    #
    # @param [Pubid::Bsi::Identifier] query the parsed query reference
    # @param [Boolean] drop_amd match base documents only (ignore supplements)
    # @param [Boolean] skip_rest ignore the free-text suffix (ExComm / Flex version)
    #
    def filter(query, drop_amd: false, skip_rest: false)
      @array.select do |i|
        hit = i.pubid or next false
        match = Bibliography.same_reference?(query, hit, skip_rest: skip_rest, drop_amd: drop_amd)
        # When matching base documents only, drop the amendment from the hit's
        # rendered id too, so the returned reference is the base document.
        i.hit[:code] = hit.base_document.to_s if drop_amd && match
        match
      end
    end
  end
end
