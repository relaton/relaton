# frozen_string_literal: true

require "digest"
require "json"
require "moxml"

module Relaton
  module Org
    module Parsers
      class Etsi
        # One reading of the pages a run fetched: the selector's rows by the
        # number the portal addresses each body by, the closed register's rows
        # by the designation each states, and the public listing's group cards,
        # each of which states the kind of the body its name names. The digest
        # of each page identifies the reading wherever a record cites it.
        #
        # The rows a reading sets aside are the selector's entries the
        # exclusions scheme holds as not units, and the group cards whose body
        # the selector lists no row for.
        class Snapshot
          # One page of the public listing's AJAX result, as it was read: the
          # address it was read from, the digest of what it held, and the
          # group cards it stated, each by the acronym it names the body by
          # and with the name and the kind it states
          Reading = Struct.new(:page, :sha256, :cards, keyword_init: true)

          # The markup the pages are read by, each read from the node it
          # states something of: the links of the selector's table, the rows of
          # the closed register's table, and the cards of the public listing
          SELECTOR_LINKS = "//table[contains(@id,'tbSelectorTable')]" \
                           "//a[contains(@href,'tbid=')]"
          CLOSED_ROWS = "//table[.//th[normalize-space(.)='Closing date']]" \
                        "//tr[td]"
          GROUP_CARDS = ".//article[./p[@class='box_type']]"
          GROUP_TYPE = "./p[@class='box_type']"
          GROUP_NAME = ".//h3"

          # The seven cells a row of the closed register states
          CLOSED_COLUMNS = %i[group type description archive work-items
                              closing note].freeze

          # The number and the numbers of the groups a link of the selector
          # states, which its address carries
          TBID = /tbid=(\d+)/
          SUBTB = /SubTB=([\d,]+)/

          # The acronyms the kinds scheme holds the selector's classes and the
          # closed register's types by, and the type prefixes that name a group
          # of a body
          WHOLE_KINDS = %w[TC ISG SC EP EPP SG AC MC].freeze
          SUBGROUPS = %w[WG TG JWG].freeze

          # The acronym a name states in parentheses
          ACRONYM = /\(([^()]+)\)/

          # The words a note of the closed register states a successor by:
          # whatever they introduce is the body the note's link names
          SUCCESSOR = /(?:transferred to|creation of)\s*\z/i

          attr_reader :at, :listing_sha256, :rows, :set_aside

          #
          # @param listing [String] the selector's page
          # @param closed [String] the closed register's page
          # @param groups [Array<String>] the pages of the public listing's
          #   AJAX result, in the order the listing states them
          # @param at [String] when the pages were fetched
          def initialize(listing, closed:, at:, groups: [])
            @at = at
            @listing_sha256 = Digest::SHA256.hexdigest(listing)
            @closed_sha256 = Digest::SHA256.hexdigest(closed)
            @group_readings = groups.each_with_index.map do |content, index|
              reading_of(content, index)
            end
            @set_aside = []
            @rows = rows_in(listing, closed)
            set_aside_unmatched_cards
          end

          #
          # The selector as the source of the facts its rows state
          #
          # @return [Relaton::Org::Unit::Source]
          def listing_source
            Unit::Source.new(feed: FEED, page: FEED_URL, at: at,
                             sha256: listing_sha256)
          end

          #
          # The closed register as the source of the facts its rows state
          #
          # @return [Relaton::Org::Unit::Source]
          def closed_source
            Unit::Source.new(feed: CLOSED, page: CLOSED_URL, at: at,
                             sha256: @closed_sha256)
          end

          #
          # The sources of the facts a record states: the page its row was
          # read from, the page of the public listing its kind was read from
          # where one stated it, and the selector where a closed row states a
          # parent the selector holds
          #
          # @param row [Hash] one row of the reading
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources_of(row)
            sources = [row["source"]]
            sources << row["kind-source"] if row["kind-source"]
            sources << listing_source if row["parent-tbid"]
            sources.uniq
          end

          private

          # The rows the registers state, the selector's first
          def rows_in(listing, closed)
            selector = selector_rows_in(listing)
            @selector_rows = selector
            (selector + closed_rows_in(closed)).to_h do |row|
              [row["key"], row]
            end
          end

          # The selector's rows, each with the kind its group card states
          # where one states it, and the entries set aside that are not units
          def selector_rows_in(listing)
            document_of(listing).xpath(SELECTOR_LINKS).filter_map do |link|
              selector_row_of(link)
            end
          end

          # A row of the selector, set aside where the exclusions scheme holds
          # its entry as not a unit
          def selector_row_of(link)
            row = row_of_link(link)
            if Schemes.excluded?(SCHEME, row["name"])
              @set_aside << row["name"]
              return nil
            end

            state_kind_of(row)
            row
          end

          # The rows the closed register states, their keys minted so the
          # designations the register repeats stay distinct
          def closed_rows_in(closed)
            rows = document_of(closed).xpath(CLOSED_ROWS).filter_map do |tr|
              cells = tr.xpath("./td")
              next unless cells.length == CLOSED_COLUMNS.length

              closed_row_of(cells)
            end
            keys_of(rows)
          end

          # A row of the selector: the number the portal addresses the body
          # by, the acronym its link prints, the name its link states, the
          # class the portal gives it, and the numbers of the groups the
          # SubTB parameter states beside its own
          def row_of_link(link)
            tbid = link["href"].to_s[TBID, 1]
            {
              "key" => tbid, "origin" => "listing", "tbid" => tbid,
              "acronym" => text_of(link), "name" => link["title"],
              "class" => link.parent["class"],
              "children" => link["href"].to_s[SUBTB, 1].to_s.split(",") -
                [tbid],
              "source" => listing_source
            }
          end

          # The kind of a selector's row, which the public listing's card
          # states where one states it: a row the listing states no card for
          # carries the word its class or its name states, which the record
          # reads
          def state_kind_of(row)
            reading = @group_readings.find do |candidate|
              candidate.cards.key?(row["acronym"])
            end
            return unless reading

            row["kind"] = reading.cards[row["acronym"]][:kind]
            row["kind-source"] = source_of(reading)
          end

          # A row of the closed register: the group, the type and the
          # description its cells state, the closing date it dates the closure
          # by, the note the closure was recorded in, the numbers the note's
          # statements of a transfer or a creation point at, and the number of
          # the body its group names where the selector lists one. The cells
          # are read by the column the register states each fact in
          def closed_row_of(cells)
            texts = CLOSED_COLUMNS.zip(cells.map { |c| text_of(c) }).to_h
            closed_row_of_texts(texts, cells.last)
          end

          def closed_row_of_texts(texts, note_cell)
            {
              "origin" => "closed", "group" => texts[:group],
              "type" => texts[:type], "name" => texts[:description],
              "closing" => texts[:closing], "note" => texts[:note],
              "successors" => successors_of(note_cell),
              "parent-tbid" => parent_tbid_of(texts[:group], texts[:type]),
              "source" => closed_source
            }
          end

          # The number the portal addresses the group a closed row states by,
          # where the row states a group of a body the selector lists: a row
          # whose type names a group of a body, and whose group the selector
          # lists, states the closure of a group of that body, and every other
          # row states the closure of a body
          def parent_tbid_of(group, type)
            return unless SUBGROUPS.any? { |kind| type.start_with?(kind) }

            acronyms[group]
          end

          # The selector's bodies by the acronym their links print
          def acronyms
            @acronyms ||= @selector_rows
              .to_h { |row| [row["acronym"], row["tbid"]] }
          end

          # The keys of the closed register's rows: a slug of the group the
          # row states, of the group and its type where the row states a group
          # of a body or the register states the group more than once, and of
          # the group, its type and its description where that is still taken
          def keys_of(rows)
            grouped = rows.group_by { |row| row["group"] }
            first = rows.to_h { |row| [row, first_key_of(row, grouped)] }
            keys_of_repeated(first, rows)
          end

          # The key a row's group states: the group, and the group with its
          # type where the register states the group more than once or the row
          # states a group of a body
          def first_key_of(row, grouped)
            group = row["group"]
            return "#{group} #{row['type']}" if repeated_group?(row, grouped)

            group
          end

          # Whether the register states the group a row states more than once,
          # or the row states a group of a body
          def repeated_group?(row, grouped)
            grouped[row["group"]].length > 1 || row["parent-tbid"]
          end

          def keys_of_repeated(first, rows)
            repeated = first.values.tally.select { |_key, count| count > 1 }
            rows.each do |row|
              key = first[row]
              key = "#{key} #{row['name']}" if repeated[key]
              row["key"] = slugify(key)
            end
            rows
          end

          # The numbers the note of a closed row states a successor by: the
          # links its statements of a transfer or a creation point at
          def successors_of(cell)
            tbids = []
            leading = +""
            cell.each_node do |node|
              if node.is_a?(Moxml::Element)
                tbids << successor_tbid_of(node, leading)
              elsif node.is_a?(Moxml::Text)
                leading << node.text.to_s
              end
            end
            tbids.uniq.compact
          end

          # The number an anchor of the note states a successor by, where the
          # note states one: the portal's address an anchor carries, and the
          # statement of a transfer or of a creation the text before it ends
          def successor_tbid_of(node, leading)
            return unless node.name == "a"

            tbid = node["href"].to_s[TBID, 1]
            tbid if tbid && successor_stated?(leading)
          end

          # Whether the note states the link a successor by: the text the
          # anchor follows, which a statement of a transfer or of a creation
          # ends, and which a pointer to where a body's documents are states
          # nothing of
          def successor_stated?(leading)
            SUCCESSOR.match?(leading.gsub(/[[:space:]]+/, " "))
          end

          # The cards of the public listing the selector holds no row for, set
          # aside with the names they state: the listing states working groups
          # of bodies the selector holds under a body of its own, which
          # neither register states a row of
          def set_aside_unmatched_cards
            @group_readings.each do |reading|
              reading.cards.each do |acronym, card|
                next if acronyms.key?(acronym)

                @set_aside << card[:name]
              end
            end
          end

          # One page of the public listing's AJAX result, as the reading read
          # it: the group cards it stated, by the acronym each names the body
          # by, with the name and the kind each states
          def reading_of(content, index)
            Reading.new(page: format(GROUPS_DATA_URL, page: index + 1),
                        sha256: Digest::SHA256.hexdigest(content),
                        cards: cards_in(content))
          end

          # The group cards a page of the public listing states, by the
          # acronym each names the body by
          def cards_in(content)
            results = JSON.parse(content)["results"].to_s
            document_of(results).xpath(GROUP_CARDS).each_with_object({}) do
              |card, cards|
              state_card_of(card, cards)
            end
          end

          def state_card_of(card, cards)
            name = text_of(card.xpath(GROUP_NAME).first)
            kind = text_of(card.xpath(GROUP_TYPE).first)
            cards[acronym_of(name)] = { name: name, kind: kind_term_of(kind) }
          end

          # The acronym a name states in parentheses, where it states any, and
          # the name where it states none
          def acronym_of(name)
            name[ACRONYM, 1] || name
          end

          # The kind a group card states: the words it prints before the
          # abbreviation it parenthesizes
          def kind_term_of(kind)
            kind[/\A[^()]*/].to_s.strip
          end

          # The source of a page of the public listing's AJAX result
          def source_of(reading)
            Unit::Source.new(feed: GROUPS, page: reading.page, at: at,
                             sha256: reading.sha256)
          end

          # The root of a page, which every selector is read from: a relative
          # selector read from the document itself finds nothing, and the same
          # selector read from its root finds what a page states
          def document_of(content)
            Moxml.new.parse_html(content).root
          end

          # The text of a node as the page states it, with the whitespace run
          # together
          def text_of(node)
            node.text.gsub(/[[:space:]]+/, " ").strip
          end

          # The slug of a designation, as the register writes one
          def slugify(notation)
            notation.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
          end
        end
      end
    end
  end
end
