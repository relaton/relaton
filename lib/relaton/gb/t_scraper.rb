# encoding: UTF-8
# frozen_string_literal: true

require_relative "../core/escape"
require "moxml"
require_relative "../core/http_agent"
require_relative "scraper"
require_relative "hit_collection"
require_relative "hit"

module Relaton
  module Gb
    # Social standard scarpper.
    module TScraper
      extend Scraper

      # The group-standard portal (relaton-gb#43: over HTTPS).
      BASE_URL = "https://www.ttbz.org.cn"

      class << self
        # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
        # @param text [String]
        # @return [Relaton::Gb::HitCollection]
        def scrape_page(text)
          url = "#{BASE_URL}/Home/Standard?searchType=2&key=" \
                "#{Relaton::Core::Escape.escape(text.tr('-', [8212].pack('U')))}"
          doc = agent.get(url)
          table = '//table[contains(@class, "standard_list_table")]'
          rows = doc.xpath("#{table}/tbody/tr | #{table}/tr")
          hits = rows.flat_map do |row|
            tds = row.xpath("./td")
            tds.each_with_index.filter_map do |td, i|
              link = td.at_xpath("./a")
              next unless link && i >= 4

              # The anchor's td: the code is the 4th preceding td, the status
              # the immediately preceding one (Moxml has no preceding-sibling
              # axis; index the row's tds instead).
              docref = tds[i - 4].text.gsub(/â\u0080\u0094/, "-")
              status = tds[i - 1].text.delete "\r\n"
              pid = link[:href].sub(%r{/$}, "")
              Hit.new pid: pid, docref: docref, status: status, scraper: self
            end
          end
          HitCollection.new hits
        rescue Relaton::Core::HttpError => e
          return nil if e.response_code == "404"

          raise Relaton::RequestError, "Cannot access #{url}: #{e.message}"
        rescue Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
          raise Relaton::RequestError, "Cannot access #{url}: #{e.message}"
        end
        # rubocop:enable Metrics/MethodLength, Metrics/AbcSize

        # @param hit [RelatonGb::Hit] standard's page path
        # @return [RelatonGb::GbBibliographicItem]
        def scrape_doc(hit)
          src = "#{BASE_URL}#{hit.pid}"
          doc = agent.get(src)
          ItemData.new(**scrapped_data(doc, src, hit))
        rescue Relaton::Core::HttpError, Timeout::Error, SocketError,
               SystemCallError, OpenSSL::SSL::SSLError => e
          raise Relaton::RequestError, "Cannot access #{src}: #{e.message}"
        end

        def agent
          Relaton::Context.current.fetch(:gb_t_scraper_agent) do
            Relaton::Core::HttpAgent.new
          end
        end

        private

        # rubocop:disable Metrics/MethodLength
        # @param doc [Moxml::Document]
        # @param src [String]
        # @param hit [RelatonGb::Hit]
        # @return [Hash]
        def scrapped_data(doc, src, hit)
          # docid_xpt  = '//td[contains(.,"标准编号")]/following-sibling::td[1]'
          # status_xpt = '//td[contains(.,"标准状态")]/following-sibling::td[1]/span'
          {
            # committee: get_committee(doc, hit.docref),
            docid: get_docid(hit.docref),
            title: get_titles(doc),
            doctype: get_type,
            docstatus: get_status(doc, hit.status),
            gbtype: gbtype,
            ccs: get_ccs(doc),
            ics: get_ics(doc),
            link: [{ type: "src", content: src }],
            date: get_dates(doc),
            language: ["zh"],
            script: ["Hans"],
            structuredidentifier: fetch_structuredidentifier(hit.docref),
          }
        end
        # rubocop:enable Metrics/MethodLength

        # def get_committee(doc, _ref)
        #   {
        #     name: doc.xpath('//td[.="团体名称"]/following-sibling::td[1]').text,
        #     type: "technical",
        #   }
        # end

        def get_titles(doc)
          xpz = '//td[contains(.,"中文标题")]/following-sibling::td[1]'
          titles = Bib::Title.from_string doc.at_xpath(xpz)
            .text, "zh", "Hans"
          xpe = '//td[contains(.,"英文标题")]/following-sibling::td[1]'
          ten = doc.xpath(xpe).text
          return titles if ten.empty?

          titles + Bib::Title.from_string(ten, "en", "Latn")
        end

        def gbtype
          { scope: "social-group", prefix: "T", mandate: "mandatory",
            topic: "other" }
        end

        def get_ccs(doc)
          [doc.xpath('//td[contains(.,"中国标准分类号")]/following-sibling::td[1]')
            .text.gsub(/[\r\n]/, "").strip.match(/^[^\s]+/).to_s]
        end

        def get_ics(doc)
          xpath = '//td[contains(.,"国际标准分类号")]/following-sibling::td[1]/span'
          ics = doc.xpath(xpath).text.match(/^[^\s]+/).to_s
          field, group, subgroup = ics.split "."
          [{ field: field, group: group.ljust(3, "0"), subgroup: subgroup }]
        end

        def get_dates(doc)
          d = doc.xpath('//td[contains(.,"发布日期")]/following-sibling::td[1]/span')
            .text.match(/(?<y>\d{4})[^\d]+(?<m>\d{2})[^\d]+(?<d>\d{2})/)
          [{ type: "published", on: "#{d[:y]}-#{d[:m]}-#{d[:d]}" }]
        end
      end
    end
  end
end
