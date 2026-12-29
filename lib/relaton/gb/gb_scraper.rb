# encoding: UTF-8
# frozen_string_literal: true

require_relative "../core/escape"
require "moxml"
require_relative "../core/http_agent"
require_relative "scraper"

module Relaton
  module Gb
    # National standard scraper.
    module GbScraper
      extend Scraper
      SEARCH_URL = "https://openstd.samr.gov.cn/bzgk/gb/std_list"
      DOC_URL = "http://openstd.samr.gov.cn/bzgk/gb/newGbInfo?hcno="

      # Net::HTTP's 60 s default open timeout is how an unreachable
      # openstd.samr.gov.cn cost ~60 s per GB reference (a document can pay
      # it twice): the portal's search endpoint goes unresponsive while its
      # root still answers (relaton#977). Bounded here so a dead portal
      # fails in seconds; RELATON_GB_TIMEOUT overrides the open timeout.
      OPEN_TIMEOUT = (ENV["RELATON_GB_TIMEOUT"] || 10).to_f
      READ_TIMEOUT = 30

      class << self
        # @param text [Strin] code of standard for serarch
        # @return [RelatonGb::HitCollection]
        def scrape_page(text) # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
          doc = agent.get("#{SEARCH_URL}?p.p2=#{Relaton::Core::Escape.escape(text)}")
          hits = doc.xpath(
            "//table[contains(@class, 'result_list')]/tbody[2]/tr",
          ).map do |h|
            ref = h.at_xpath "./td[2]/a"
            pid = ref[:onclick].match(/[0-9A-F]+/).to_s
            status = h.at_xpath("./td[7]").text.strip
            rdate = h.at_xpath("./td[8]").text.strip
            Hit.new pid: pid, docref: ref.text, scraper: self,
                    release_date: rdate, status: status
          end
          HitCollection.new hits.sort_by(&:release_date).reverse
        rescue Relaton::Core::HttpError, Timeout::Error, SocketError,
               SystemCallError, OpenSSL::SSL::SSLError => e
          raise Relaton::RequestError, e.message
        end

        def agent
          Relaton::Context.current.fetch(:gb_scraper_agent) do
            Relaton::Core::HttpAgent.new.tap do |a|
              a.open_timeout = OPEN_TIMEOUT
              a.read_timeout = READ_TIMEOUT
            end
          end
        end

        # @param hit [RelatonGb::Hit] standard's page id
        # @return [RelatonGb::GbBibliographicItem]
        def scrape_doc(hit)
          src = DOC_URL + hit.pid
          doc = agent.get src
          ItemData.new(**scrapped_data(doc, src, hit))
        rescue Relaton::Core::HttpError, Timeout::Error, SocketError,
               SystemCallError, OpenSSL::SSL::SSLError => e
          raise Relaton::RequestError, e.message
        end

        # @param doc [Nokogiri::HTML]
        # @param _ref [String]
        # @return [Hash]
        #   * :type [String]
        #   * :name [String]
        # def get_committee(doc, _ref)
        #   name = doc.at_xpath("//div[contains(., '归口单位') or contains(., '归口部门')]/following-sibling::div")
        #   Committee.new(type: "technical", content: name.text.delete("\r\n\t\t"))
        # end
      end
    end
  end
end
