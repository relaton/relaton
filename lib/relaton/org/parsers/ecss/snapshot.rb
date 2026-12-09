# frozen_string_literal: true

require "digest"
require "moxml"
require "uri"

module Relaton
  module Org
    module Parsers
      class Ecss
        # One page as it was read: what it is, where it is published, when it
        # was fetched and the digest of what it held, which identifies the
        # reading wherever a record cites it.
        class Feed
          attr_reader :feed, :page, :at, :sha256

          #
          # @param feed [String] the page, as a record names it
          # @param page [String] where it is published
          # @param content [String] what it held
          # @param at [String] when it was fetched
          def initialize(feed, page, content, at:)
            @feed = feed
            @page = page
            @at = at
            @sha256 = Digest::SHA256.hexdigest(content)
            @document = Moxml.new.parse_html(content).root
          end

          #
          # The page as the source of the facts a record states
          #
          # @return [Relaton::Org::Unit::Source]
          def source
            Unit::Source.new(feed: feed, page: page, at: at, sha256: sha256)
          end

          #
          # The nodes a path selects on the page
          #
          # @param path [String] an XPath
          # @return [Array]
          def select(path)
            document ? document.xpath(path).to_a : []
          end

          private

          attr_reader :document
        end

        # One reading of the pages the ECSS site publishes: the unit rows the
        # composition, the boards and the TAAR list state, the branches the
        # news of the I-Branch enumerates, and the rows the reading sets
        # aside, each with the class the exclusions scheme gives it and a
        # count that names no person, because the site names a person for
        # every post and every seat and the record carries none of them.
        class Snapshot
          # The composition rows a record is built from, by the key the
          # reading gives the unit
          COMPOSITION = {
            "ECSS Steering Board" => "steering-board",
            "ECSS Technical Authority" => "technical-authority",
          }.freeze

          # The word the composition states the kind of each of those units
          # by, in the title of the link it names it with
          COMPOSITION_KINDS = {
            "steering-board" => "Steering Board",
            "technical-authority" => "Technical Authority",
          }.freeze

          # The group headings a board page states the seats of a unit by,
          # and the role the seats hold, as the member_roles scheme holds the
          # term for it. Every other heading states posts: the officers of
          # the board, the chairman of another body it seats, its advisors
          # and, on the Technical Authority's page, its observers and
          # experts, which the page names people for and the record carries
          # none of.
          SEATS_OF = {
            "Voting representatives" => "Voting representative",
            "Non-voting ECSS members" => "Non-voting ECSS member",
            "SB Observers" => "SB Observer",
          }.freeze

          POSTS_NOTE = "the posts the page states, named with the people " \
                       "that hold them and carried for none of them"

          MONTHS = {
            "January" => "01", "February" => "02", "March" => "03",
            "April" => "04", "May" => "05", "June" => "06", "July" => "07",
            "August" => "08", "September" => "09", "October" => "10",
            "November" => "11", "December" => "12"
          }.freeze
          MONTH_PATTERN = MONTHS.keys.join("|").freeze

          COMPOSITION_ITEMS = "//div[contains(@class,'pageContent')]" \
                              "//ul/li"
          BRANCHES_PARAGRAPH = /\b([A-Z])\s+\(([^()]+)\)/
          NEW_BRANCH = /The new I-branch covers ([^.]+)\./m

          attr_reader :at, :set_aside

          #
          # @param contents [Hash{String => String}] the pages, by the key the
          #   parser names each
          # @param at [String] when the pages were fetched
          def initialize(contents, at:)
            @at = at
            @rows = {}
            @set_aside = []
            @feeds = feeds_of(contents)
            @sha256 = Digest::SHA256.hexdigest(
              Ecss::PAGES.keys.map { |key| contents[key].to_s }.join,
            )
            read_pages
          end

          #
          # The unit rows the reading states, in the order the pages stated
          # them
          #
          # @return [Array<Hash>]
          def rows
            @rows.values
          end

          #
          # The sources of the pages the reading held, for a record that
          # states a fact no single page states
          #
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources
            @feeds.values.map(&:source)
          end

          #
          # The source of one page, by the feed a record names it with
          #
          # @param feed [String]
          # @return [Relaton::Org::Unit::Source]
          def source_of(feed)
            @feeds.fetch(feed).source
          end

          #
          # The digest of what the reading held, which identifies it where a
          # record cites the reading itself
          #
          # @return [String]
          def sha256
            @sha256
          end

          private

          # The pages of the reading, each as a feed, in the order the parse
          # names them
          def feeds_of(contents)
            Ecss::PAGES.to_h do |key, shape|
              [shape[:feed],
               Feed.new(shape[:feed], URI.join(Ecss::BASE, shape[:path]).to_s,
                        contents[key].to_s, at: at)]
            end
          end

          # The pages the reading reads, in the order they are read
          def read_pages
            read_organization
            read_board("steering-board")
            read_board("technical-authority")
            read_disciplines
            read_branches
            read_members
          end

          def feed_of(key)
            @feeds.fetch(Ecss::PAGES.fetch(key)[:feed])
          end

          def add_row(row)
            @rows[row["key"]] = row
          end

          def row_of(key)
            @rows[key]
          end

          # The composition page: the entities the body states itself as
          # composed of. The Steering Board and the Technical Authority it
          # names are the roots of the register; every other row it states is
          # set aside under the class the exclusions scheme gives it, for the
          # roles and the mentions the register holds no unit for
          def read_organization
            feed = feed_of("organization")
            feed.select(COMPOSITION_ITEMS).each do |item|
              text = text_of(item)
              if (key = COMPOSITION[text])
                add_row(composition_row(key, text, feed))
              else
                set_aside_row(feed.feed, text)
              end
            end
          end

          # The keys the common shape of a unit row is held by, and what each
          # holds before a page states it
          # rubocop:disable-next Metrics/MethodLength
          def base_row(key, kind, page)
            {
              "key" => key,
              "kind" => kind,
              "kind_feed" => page,
              "names" => [],
              "name_feed" => page,
              "abbreviations" => [],
              "identifiers" => [],
              "parent" => nil,
              "parent_feed" => page,
              "members" => [],
              "status" => nil,
              "events" => [],
              "feeds" => [],
            }
          end

          def composition_row(key, text, feed)
            page = Ecss::PAGES.fetch(key)[:feed]
            base_row(key, COMPOSITION_KINDS.fetch(key), page).merge(
              "names" => [text],
              "identifiers" => [{ "scheme" => Ecss::SLUG, "notation" => key }],
              "parent" => { "organization" => true },
              "parent_feed" => feed.feed,
              "feeds" => [feed.feed],
            )
          end

          # A row of the composition the exclusions scheme holds as no unit,
          # and a row it holds none for, which the reading reports rather
          # than classes
          def set_aside_row(page, text)
            klass = Schemes.exclusion(Ecss::SCHEME, text)
            note = Schemes.exclusions(Ecss::SCHEME)
              .find { |row| row["term"] == text }
              &.fetch("note", nil)
            unless klass
              note ||= "the composition states a row the schemes hold no " \
                       "row for: #{text}"
            end
            set_aside!(page, klass, term: klass && text, note: note)
          end

          # A board page: the date the page states its data as of, the short
          # form its own posts state the board by, and the seats its tables
          # state. A table states the posts of a group or the seats of one:
          # the seats the role scheme holds are read as the memberships of
          # the organizations they belong to, and every other row is the post
          # of a person the page names, set aside with a count that names
          # nobody
          def read_board(key)
            feed = feed_of(key)
            page = content_of(feed)
            row = row_of(key)
            return unless row && page

            row["feeds"] << feed.feed
            state_board(row, page, feed)
            page.xpath(".//table")
              .each { |table| read_group(table, row, feed) }
          end

          # The date the board's page states its data as of, and the short
          # form its own posts state the board by, set on the record
          def state_board(row, page, feed)
            from = as_of_of(page)
            row["status"] = { "from" => from, "feed" => feed.feed } if from
            short = short_form_of(page)
            return unless short

            row["abbreviations"] << short
            row["abbreviations_feed"] = feed.feed
            row["identifiers"] << { "scheme" => Ecss::ABBREVIATION,
                                    "notation" => short }
          end

          # The content of a page, scoped to what the site states the page
          # itself by
          def content_of(feed)
            feed.select("//div[contains(@class,'pageContent')]").first
          end

          def as_of_of(page)
            stated = page.xpath(".//p")
              .map { |node| text_of(node) }
              .find { |text| text.start_with?("Data as of") }
            date_of(stated[/Data as of (.+)\z/, 1]) if stated
          end

          # The short form the page states the board by: the word its own
          # posts are written with, SB or TA, in the roles of the officers'
          # table the page opens with. A heading of another group may state
          # the other board's word, where the page seats that board's
          # chairman, and states it for the other board and not for this one
          def short_form_of(page)
            officers = page.xpath(".//table").first
            return unless officers

            officers.xpath(".//td | .//th")
              .map { |cell| text_of(cell) }
              .filter_map { |text| text[/\b(SB|TA)\b/, 1] }.first
          end

          def read_group(table, row, feed)
            heading = text_of(table.xpath(".//th").first)
            role = SEATS_OF[heading]
            table.xpath(".//tbody/tr").each do |table_row|
              read_group_row(table_row, row, role, feed)
            end
          end

          # One row of a board's table: a seat the role scheme holds, or the
          # post of a person the page names
          def read_group_row(table_row, row, role, feed)
            cells = table_row.xpath(".//td")
            return if cells.empty?

            if role
              read_seat(cells, row, role, feed)
            else
              set_aside!(feed.feed, "posts-and-officers", note: POSTS_NOTE)
            end
          end

          # One seat of a board: the row states the organization the seat
          # belongs to beside the person it names, and the record carries the
          # organization and never the person. An organization the page seats
          # for Eurospace states the seat in Eurospace's own words, and the
          # company the person serves beside it is carried for none of them
          def read_seat(cells, row, role, feed)
            member = member_of(text_of(cells[1]))
            membership = { "role" => role, "feed" => feed.feed }.merge(member)
            return if row["members"].any? do |held|
              held.values_at("slug", "role") ==
                membership.values_at("slug", "role")
            end

            row["members"] << membership
          end

          def member_of(text)
            if text.end_with?("(for Eurospace)")
              { "name" => "Eurospace", "slug" => "eurospace" }
            else
              abbreviation = text[/\(([^()]+)\)\z/, 1]
              name = text.sub(/\s*\([^()]+\)\z/, "").strip
              { "name" => name, "abbreviation" => abbreviation,
                "slug" => slug_of(abbreviation || name) }.compact
            end
          end

          # The TAAR page: the disciplines the list states, one unit per row,
          # the code the Discipline column states it by and the title the
          # first column states it with. Every other column states a person
          # of the discipline and the organization that person serves: the
          # record carries none of either
          def read_disciplines
            feed = feed_of("ta-area-responsibles")
            page = content_of(feed)
            return unless page

            from = as_of_stated_of(page)
            page.xpath(".//table").flat_map { |table| table.xpath(".//tr") }
              .each { |table_row| read_discipline_row(table_row, feed, from) }
          end

          # One row of the TAAR list: the cells that state a discipline build
          # its record, and the cells that state a person of it are set
          # aside; a row of headings states neither
          def read_discipline_row(table_row, feed, from)
            cells = table_row.xpath(".//td")
            return if cells.empty?

            add_row(discipline_row(cells, feed, from))
            set_aside!(feed.feed, "posts-and-officers", count: 3,
                                                        note: POSTS_NOTE)
          end

          # The date the TAAR page states its list as of, in the month and
          # year the page states the TA meeting the list was taken at with
          def as_of_stated_of(page)
            stated = page.xpath(".//p").map { |node| text_of(node) }
              .find { |text| text.include?("TAAR and DiFP list") }
            month_year_of(stated) if stated
          end

          # rubocop:disable-next Metrics/MethodLength
          def discipline_row(cells, feed, from)
            code = text_of(cells[1])
            base_row(slug_of(code), "Discipline", feed.feed).merge(
              "names" => [text_of(cells[0])],
              "identifiers" => [{ "scheme" => Ecss::DISCIPLINE,
                                  "notation" => code }],
              "parent" => { "unit" => "technical-authority" },
              "parent_feed" => feed.feed,
              "status" => { "from" => from, "feed" => feed.feed },
              "feeds" => [feed.feed],
            )
          end

          # The news of the I-Branch: the branches it enumerates, the four it
          # states as existing and the one it announces, and the working
          # group it states without naming, which the register holds no
          # record of
          def read_branches
            feed = feed_of("branches")
            dated, body = branch_nodes_of(feed)
            return unless body

            from = date_of(text_of(dated))
            existing_branches(body).each do |letter, name|
              add_row(branch_row(letter, name, feed, from))
            end
            read_new_branch(body, feed, from)
            set_aside_unnamed_group(feed)
          end

          # The elements of the news the reading reads: the date it states
          # itself published by, and the body it states the branches in
          def branch_nodes_of(feed)
            [feed.select("//div[contains(@class,'postDate')]").first,
             feed.select("//div[contains(@class,'postContent')]").first]
          end

          def set_aside_unnamed_group(feed)
            set_aside!(feed.feed, "placeholders",
                       note: "a working group the news states without " \
                             "naming it")
          end

          # The branches the news states as existing, in the letters and the
          # names its sentence states them with
          def existing_branches(body)
            text_of_paragraphs(body).join("\n").scan(BRANCHES_PARAGRAPH)
              .select do |(letter, _)|
              letter.match?(/\A[MEQU]\z/)
            end
          end

          def read_new_branch(body, feed, from)
            stated = text_of_paragraphs(body).join("\n")[NEW_BRANCH, 1]
            return unless stated

            add_row(new_branch_row(stated, feed, from))
          end

          # rubocop:disable-next Metrics/MethodLength
          def branch_row(letter, name, feed, from)
            base_row("branch-#{letter.downcase}", "Branch", feed.feed).merge(
              "names" => [name],
              "identifiers" => [{ "scheme" => Ecss::BRANCH,
                                  "notation" => letter }],
              "parent" => { "organization" => true },
              "parent_feed" => feed.feed,
              "status" => { "from" => from, "feed" => feed.feed },
              "feeds" => [feed.feed],
            )
          end

          # The branch the news announces: the news dates its own
          # publication, and states the branch as created, which the record
          # states as the formation the news decided
          def new_branch_row(name, feed, from)
            row = branch_row("I", name.strip, feed, from)
            row["events"] = [{ "type" => "formation", "date" => from,
                               "feed" => feed.feed }]
            row
          end

          # The members page: the member categories of the body itself, which
          # the register holds as an organization and not as a unit. The
          # organizations the page names are set aside with the class the
          # exclusions scheme gives the category, named for what they are and
          # never for who serves on the boards
          def read_members
            feed = feed_of("members")
            page = content_of(feed)
            return unless page

            category = nil
            page.xpath(".//h2 | .//p").each do |node|
              category = read_member_node(feed, category, node)
            end
          end

          # One element of the members page: a heading names the category
          # the rows under it belong to, and a row is one of its members
          def read_member_node(feed, category, node)
            return text_of(node) if node.name == "h2"

            read_member_row(feed, category, text_of(node))
            category
          end

          def read_member_row(feed, category, text)
            return if text.empty?

            set_aside!(feed.feed,
                       Schemes.exclusion(Ecss::SCHEME, category),
                       term: category, terms: [text])
          end

          # A row the reading sets aside, counted with the rows of its page
          # that state the same thing: the rows that state a person are
          # counted and never named
          # rubocop:disable-next Metrics/ParameterLists
          def set_aside!(page, klass, count: 1, term: nil, note: nil,
                         terms: nil)
            entry = set_aside_entry_of(page, klass, term, note)
            entry["count"] += count
            entry["terms"] = Array(entry["terms"]) + Array(terms) if terms
            entry
          end

          # The entry of a page a row is counted with, held where the page
          # states it already
          def set_aside_entry_of(page, klass, term, note)
            found = @set_aside.find do |held|
              held.values_at("page", "class", "term", "note") ==
                [page, klass, term, note]
            end
            return found if found

            @set_aside << { "page" => page, "class" => klass, "count" => 0,
                            "term" => term, "note" => note }
            @set_aside.last
          end

          # The paragraphs a page states, in the order it states them
          def text_of_paragraphs(body)
            body.xpath(".//p").map { |node| text_of(node) }.reject(&:empty?)
          end

          def text_of(node)
            node.text.gsub(/[[:space:]\u00A0]+/, " ").strip
          end

          # The key a code or a name is held by: its own words, lower-cased
          # and joined where the body writes them apart
          def slug_of(text)
            text.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
          end

          # A date the site states by day, month and year, at the precision
          # it states it
          def date_of(text)
            match = text.match(
              /(?<day>\d{1,2})\s+(?<month>#{MONTH_PATTERN})\s+(?<year>\d{4})/o,
            )
            format("%<year>04d-%<month>02d-%<day>02d",
                   year: match[:year].to_i, day: match[:day].to_i,
                   month: MONTHS.fetch(match[:month]))
          end

          # A date the site states by month and year alone
          def month_year_of(text)
            match = text.match(
              /(?<month>#{MONTH_PATTERN})\s+(?<year>\d{4})/o,
            )
            format("%<year>04d-%<month>02d", year: match[:year].to_i,
                                             month: MONTHS.fetch(match[:month]))
          end
        end
      end
    end
  end
end
