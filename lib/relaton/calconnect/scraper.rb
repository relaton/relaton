require "digest"
require_relative "../core/http_agent"
require_relative "model/item"
require_relative "model/bibdata"

module Relaton
  module Calconnect
    class Scraper
      include Core::HashKeysSymbolizer
      include Core::ArrayWrapper

      SITE_URL = "https://standards.calconnect.org".freeze

      # @param hit [Hash] entry of `items` from /catalog.json
      # @return [Hash] the entry of `files` that describes the RXL
      # @raise [Relaton::Calconnect::Error] if the entry has no RXL
      def self.rxl_file(hit)
        Array(hit["files"]).find { |file| file["format"] == "rxl" } or
          raise Error, "No RXL file in the catalogue entry `#{hit['slug']}`"
      end

      # @param errors [Hash] error tracking hash
      def initialize(errors = {})
        @errors = errors
      end

      #
      # Download the RXL of a catalogue entry and parse it into a bibitem.
      #
      # @param hit [Hash] entry of `items` from /catalog.json
      #
      # @return [Relaton::Calconnect::ItemData] bibliographic item
      #
      def parse_page(hit)
        Item.from_xml normalize_rxl(download_rxl(hit))
      end

      private

      def download_rxl(hit)
        file = self.class.rxl_file hit
        url = URI.join(SITE_URL, file["url"]).to_s
        rxl = agent.get(url).body
        verify_digest rxl, file["sha256"], url
        rxl
      rescue Relaton::Core::HttpError => e
        raise Error, "Failed to download RXL #{url}: HTTP #{e.response_code}"
      end

      def verify_digest(rxl, sha256, url)
        return if sha256.nil? || Digest::SHA256.hexdigest(rxl) == sha256

        raise Error, "RXL #{url} does not match its `sha256` in the catalogue"
      end

      def agent
        @agent ||= Relaton::Core::HttpAgent.new
      end

      def normalize_rxl(xml)
        xml.gsub(%r{(</?)technical-committee(>)}, '\1committee\2')
          .gsub(%r{type="(?:csd|CC)"(?=>)}i, '\0 primary="true"')
          .gsub(%r{type="Technical committee"}, 'type="technical-committee"')
      end
    end
  end
end
