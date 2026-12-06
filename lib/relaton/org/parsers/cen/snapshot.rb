# frozen_string_literal: true

require "digest"
require "moxml"

module Relaton
  module Org
    module Parsers
      class Cen
        # One reading of the register: the bodies its pages state, by the
        # FSP_ORG_ID the register addresses each by, the pages each was read
        # from, when they were fetched, and the digest of every page that was
        # read, which identifies it wherever a record cites it.
        #
        # A row is one body, holding the fields the pages state under the
        # register's own headings: Committee and Title on every listing row,
        # Status and Remark on the disbanded view, Scope and Secretariat from
        # the record page, and the body a structure page states it under. A
        # page that states no table the reading knows states no row.
        class Snapshot
          # Where a record page states the scope of a body, and the table it
          # states the rest of its fields in, each under its own heading
          SCOPE_XPATH = "//div[contains(@class, 'dash-inner-txt')]//p"
          FIELDS_XPATH = "//table[.//th[.//div[@class = 'title']]]"

          attr_reader :at, :sha256, :rows

          # A reading takes four pages where the ISO reader takes one
          # rubocop:disable Metrics/ParameterLists

          #
          # @param content [String] the register's active view
          # @param at [String] when the pages were fetched
          # @param disbanded [String, nil] the register's disbanded view
          # @param records [Hash{String => String}] the record page of each
          #   body read, by the FSP_ORG_ID the caller read it for
          # @param structures [Hash{String => String}] the structure page of
          #   each body read, by the FSP_ORG_ID the caller read it for
          def initialize(content, at:, disbanded: nil, records: {},
                         structures: {})
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
            @pages = Hash.new { |held, id| held[id] = [] }
            @rows = rows_in(content, disbanded, records, structures)
          end
          # rubocop:enable Metrics/ParameterLists

          #
          # The register as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            source_of(FEED, FEED_URL, sha256)
          end

          #
          # The sources of the facts a record states: the pages the body was
          # read from, in the order they were read
          #
          # @param row [Hash] one body of the reading
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources_of(row)
            @pages[row["id"]]
          end

          private

          # The bodies of the reading by the FSP_ORG_ID each states, in the
          # order the pages state them: the active view, the disbanded view,
          # the children the structure pages state, then the fields the record
          # pages state, which a body the reading holds gains
          def rows_in(content, disbanded, records, structures)
            rows = {}
            hold_listed(rows, content, source)
            if disbanded
              hold_listed(rows, disbanded, disbanded_source_of(disbanded))
            end
            hold_children(rows, structures)
            hold_fields(rows, records)
            rows
          end

          # The bodies of a listing view, each with the page it states it on
          def hold_listed(rows, content, page)
            listed_in(content).each { |row| hold(rows, row, page) }
          end

          def disbanded_source_of(content)
            source_of(DISBANDED, DISBANDED_URL, digest_of(content))
          end

          # The bodies each structure page states under the body whose page it
          # is, each with the page it states it on
          def hold_children(rows, structures)
            structures.each do |id, structure|
              page = page_source_of(STRUCTURE, STRUCTURE_URL, id, structure)
              children_in(structure).each do |row|
                hold(rows, row.merge(PARENT => id), page)
              end
            end
          end

          # The fields each record page states, gained by the body the reading
          # holds under the number the page was read for
          def hold_fields(rows, records)
            records.each do |id, record|
              next unless rows[id]

              page = page_source_of(RECORD, RECORD_URL, id, record)
              hold(rows, fields_in(record).merge("id" => id), page)
            end
          end

          # A body the reading holds: what was stated of it first stands, and
          # what a later page adds is gained; the page is held as the source of
          # both
          def hold(rows, row, page)
            id = row["id"]
            stated = rows[id]
            held = stated ? stated.merge(row) { |_key, was, _now| was } : row
            rows[id] = held
            @pages[id] << page
          end

          # The bodies a listing view states: one row per body, the fields
          # named by the table's own headings, and the FSP_ORG_ID the register
          # addresses the body by, read from the link its committee column
          # holds
          def listed_in(content)
            return [] unless content

            table = table_of(content, COMMITTEE)
            return [] unless table

            headings = table.xpath(".//tr[th][1]/th")
              .map { |th| text_of(th) }
            table.xpath(".//tr[td]").filter_map do |table_row|
              listed_row(headings, table_row)
            end
          end

          def listed_row(headings, table_row)
            cells = table_row.xpath("./td")
            link = cells.first&.at_xpath(".//a[@href]")
            id = link && id_in(link["href"])
            return nil unless id

            texts = cells.map { |cell| text_of(cell) }
            headings.zip(texts).to_h.merge("id" => id)
          end

          # The bodies a structure page states under the body whose page it
          # is: one row per subcommittee and working group it lists
          def children_in(content)
            Moxml.new.parse_html(content).xpath("//tr[td]").filter_map do |tr|
              cells = tr.xpath("./td")
              link = cells.first&.at_xpath(".//a[@href]")
              id = link && id_in(link["href"])
              next unless cells.length == 2 && id

              { "id" => id,
                COMMITTEE => text_of(link),
                TITLE => text_of(cells.last) }
            end
          end

          # The fields a record page states of one body: its scope, the CEN
          # Member that holds its secretariat with the number the register
          # gives that Member, and its CCMC programme manager. The country of
          # the chair is stated and read by nothing: the record holds no
          # attribute for it
          def fields_in(content)
            document = Moxml.new.parse_html(content)
            fields = scope_in(document)
            field_rows_in(document).each { |row| fields.merge!(row) }
            fields
          end

          def scope_in(document)
            scope = document.at_xpath(SCOPE_XPATH)
            scope ? { SCOPE => text_of(scope) } : {}
          end

          def field_rows_in(document)
            table = document.xpath(FIELDS_XPATH).first
            return [] unless table

            table.xpath(".//tr[th]").filter_map do |table_row|
              field_in(table_row)
            end
          end

          # One field of a record page under its own heading, and the number
          # the link of it addresses an organization by, where it holds one
          def field_in(table_row)
            cell = table_row.at_xpath("./td")
            return nil unless cell

            label = text_of(table_row.at_xpath("./th"))
            link = cell.at_xpath(".//a[@href]")
            fields = { label => text_of(link || cell) }
            member = link && id_in(link["href"])
            fields["#{label} id"] = member if member
            fields
          end

          # The first table of a page whose header row prints a heading
          def table_of(content, heading)
            xpath = "//table[.//th[normalize-space(.) = '#{heading}']]"
            Moxml.new.parse_html(content).xpath(xpath).first
          end

          # The FSP_ORG_ID a link addresses a body by
          def id_in(href)
            href[%r{FSP_ORG_ID:(\d+)}, 1]
          end

          def source_of(feed, page, digest)
            Unit::Source.new(feed: feed, page: page, at: at, sha256: digest)
          end

          def page_source_of(feed, address, id, page)
            source_of(feed, format(address, id: id), digest_of(page))
          end

          def digest_of(content)
            Digest::SHA256.hexdigest(content.to_s)
          end

          # The text of a node as the page writes it, with nothing inside it
          # altered: a note keeps the line breaks that separate its statements
          def text_of(node)
            node.text.strip
          end
        end
      end
    end
  end
end
