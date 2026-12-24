# frozen_string_literal: true

require "json"

require "net/http"
require "securerandom"
require "uri"

module Relaton
  module Un
    class HitCollection < Core::HitCollection
      API_BASE = "https://documents.un.org/api"

      # Factory method — performs the API search and populates hits.
      # @param text [String] symbol to search for
      # @return [HitCollection]
      def self.search(text)
        hc = new(text)
        hc.send(:fetch_hits)
        hc
      end

      private

      def fetch_hits
        response = search_api(@ref)
        response&.each { |data| @array << Hit.new(data, self) }
      end

      def search_api(text) # rubocop:disable Metrics/MethodLength
        uri = URI("#{API_BASE}/search?l=en&rid=#{SecureRandom.uuid}")
        request = Net::HTTP::Post.new(uri)
        request["Content-Type"] = "application/json"
        request["Authorization"] = "Access #{TokenGenerator.generate}"
        request["Cache-Control"] = "public, max-age=0"
        request.body = JSON.generate(search_body(text))
        resp = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
        return unless resp.is_a?(Net::HTTPSuccess)

        body = Relaton::Json.parse_external(resp.body)
        return unless body["status"] == 1

        body.dig("body", "data")
      end

      def search_body(text) # rubocop:disable Metrics/MethodLength
        {
          symbol: text, jobNumber: "", publicationDate: "* TO *",
          releaseDate: "* TO *", title: "", subject: "", session: "",
          agenda: "", truncation: false,
          fullTextSearch: { language: "en", searchText: "" },
          sortOptions: { sortField: "Sort by relevance" },
          pagination: { currentPage: 1, itemsPerPage: 20 },
          screenLanguage: "en", tcodes: [],
        }
      end
    end
  end
end
