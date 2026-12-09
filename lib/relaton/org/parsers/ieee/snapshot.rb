# frozen_string_literal: true

require "digest"
require "moxml"
require "uri"

module Relaton
  module Org
    module Parsers
      class Ieee
        # One reading of the pages a run fetched: what each page states about
        # the Board and its standing committees, the Industry Connections
        # activities and the 802 committee and its groups, and the pages each
        # was read from with when they were fetched and the digest of what
        # they held. The class of page a page is, the address it is published
        # at states; a row a page states stands where another page states it
        # again, and the digest of what a page held identifies it wherever a
        # record cites it. The rosters the pages state name the people that
        # hold the posts: the reading counts the rows it sets aside and
        # carries none of the people.
        class Snapshot
          # One page as it was read: what it is, where it is published, when
          # it was fetched and the digest of what it held
          Feed = Struct.new(:feed, :page, :at, :content, keyword_init: true) do
            def sha256
              Digest::SHA256.hexdigest(content.to_s)
            end
          end

          # The address each class of page is published at
          SASB = %r{\Ahttps://standards\.ieee\.org/about/sasb/\z}
          COMMITTEE =
            %r{\Ahttps://standards\.ieee\.org/about/sasb/
               (nescom|revcom|audcom|patcom|procom)/\z}x
          IC_GROUPS = %r{\Ahttps://standards\.ieee\.org
                         /industry-connections/groups/\z}x
          LMSC = %r{\Ahttps://www\.ieee802\.org/\z}

          # The links a page states: the standing committee pages the page of
          # the Board states, the Industry Connections activities the Groups
          # page states as current, the ones it states as closed, and the
          # groups of the 802 committee its listing states
          COMMITTEE_SLUG = %r{/about/sasb/([a-z]+)/\z}
          COMMITTEE_HREF = %r{/about/sasb/
                              (nescom|revcom|audcom|patcom|procom)/\z}x
          ACTIVITY_SLUG = %r{/industry-connections/activities/([a-z0-9-]+)/}
          ACTIVITY_HREF = %r{\Ahttps://standards\.ieee\.org
                             /industry-connections/activities/[a-z0-9-]+/\z}x
          CLOSED_SLUG = %r{/industry-connections/closed-activities/
                           ([a-z0-9-]+)/}x
          GROUP_HREF = %r{\A\./(\d+)(/index\.shtml)?\z}

          # The elements a page states its facts in: the path the pages state
          # themselves and their parentage by, the heading a page states the
          # unit by, and the paragraphs a page states
          BREADCRUMB = "//ol[contains(@class,'breadcrumb')]/li"
          HEADING = "//main//h2 | //h1[contains(@class,'page-title')]"
          GROUP_LISTING =
            "//h2[contains(., 'Working Groups')]/following-sibling::ul[1]"

          # A unit as the site states it by: the word About the before the
          # name where the site states it so, and the short form in
          # parentheses where it states one
          NAMED = /\A(?:About[[:space:]]+the[[:space:]]+)?
                  (?<name>.+?)[[:space:]]*\((?<acronym>[^()]+)\)\z/x

          # A unit as the listing of the 802 committee states it: the
          # designation, then the name
          GROUPED = /\A(?<designation>802\.\d+)[[:space:]]+(?<name>.+)\z/

          # The sentence the page of the Board states the body it was
          # established and appointed by
          APPOINTED = /Established[[:space:]]+and[[:space:]]+appointed
                       [[:space:]]+by[[:space:]]+the[[:space:]]
                       (?<name>IEEE[[:space:]]SA[[:space:]]Board
                       [[:space:]]of[[:space:]]Governors)
                       [[:space:]]*\((?<abbreviation>BOG)\)/x

          # The tables a page states its rosters in, and the table the page of
          # the Board states the program representatives in
          ROSTER = "//div[contains(@class,'members-table')]//table"
          REPRESENTATIVES = "//table[contains(@class,'wpDataTable')]"

          POSTS_NOTE = "the posts the page states, named with the people " \
                       "that hold them and carried for none of them"

          attr_reader :at, :set_aside

          #
          # @param pages [Array<Relaton::Org::Parsers::Ieee::Page>] the pages
          #   of the reading, in the order they were read
          # @param at [String] when the pages were fetched
          def initialize(pages, at:)
            @at = at
            @pages = pages
            @feeds = {}
            @sources = {}
            @rows = {}
            @set_aside = []
            pages.each { |page| read(page) }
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
            @feeds.values.map { |feed| source_of(feed.page) }
          end

          #
          # The source of one page, by the address it was read from
          #
          # @param page [String]
          # @return [Relaton::Org::Unit::Source]
          def source_of(page)
            @sources[page] ||= begin
              feed = @feeds.fetch(page)
              Unit::Source.new(feed: feed.feed, page: feed.page, at: at,
                               sha256: feed.sha256)
            end
          end

          #
          # The digest of what the reading held, which identifies it wherever
          # a record cites the reading itself
          #
          # @return [String]
          def sha256
            Digest::SHA256.hexdigest(@pages.map(&:content).join)
          end

          class << self
            #
            # The pages of the standing committees the page of the Board
            # states, in the order it states them
            #
            # @param sasb_page [Relaton::Org::Parsers::Ieee::Page]
            # @return [Array<String>]
            def committee_pages_in(sasb_page)
              document_of(sasb_page).xpath(ANCHORS)
                .filter_map do |link|
                next unless link["href"].to_s.match?(COMMITTEE_HREF)

                URI.join(sasb_page.url.to_s, link["href"]).to_s
              end.uniq.grep(COMMITTEE)
            end

            #
            # The root of a page, which every selector is read from: a
            # relative selector read from the document itself finds nothing,
            # and the same selector read from its root finds what a page
            # states
            #
            # @param page [Relaton::Org::Parsers::Ieee::Page]
            # @return [Moxml::Element]
            def document_of(page)
              Moxml.new.parse_html(page.content.to_s).root
            end
          end

          ANCHORS = "//a[@href]"

          private

          attr_reader :pages

          # What a page states, by the class of page its address names: a
          # page a run fetched nothing of states nothing, and the reading
          # holds it only as a page it read
          def read(page)
            feed = feed_of(page)
            return unless feed

            register(page, feed)
            return if page.content.to_s.strip.empty?

            read_stated(page)
          end

          # The page the reading holds, as a source of the facts its records
          # state
          def register(page, feed)
            @feeds[page.url.to_s] ||= Feed.new(
              feed: feed, page: page.url.to_s, at: at, content: page.content,
            )
          end

          # What a page that states anything states, by the class of page its
          # address names
          def read_stated(page)
            case page.url.to_s
            when SASB then read_sasb(page)
            when COMMITTEE then read_committee(page)
            when IC_GROUPS then read_activities(page)
            when LMSC then read_lmsc(page)
            end
          end

          # The name of a page's feed: the class of page the site publishes by
          # its address
          def feed_of(page)
            case page.url.to_s
            when SASB then Ieee::FEED
            when COMMITTEE then Ieee::COMMITTEE_FEED
            when IC_GROUPS then Ieee::IC_FEED
            when LMSC then Ieee::LMSC_FEED
            end
          end

          # The keys a unit row is held by, and what each holds before a page
          # states it
          def row_of(slug, kind, page)
            @rows[slug] ||= { "slug" => slug, "kind" => kind,
                              "kind_page" => page.url.to_s, "names" => [],
                              "name_page" => nil, "identifiers" => [],
                              "identifier_page" => nil,
                              "status_page" => page.url.to_s, "parent" => nil,
                              "parent_page" => nil, "pages" => [] }
          end

          # The page of the Board: the Board it states itself by, the body it
          # states it was established and appointed by, the standing
          # committees its links state, and the rosters it states, which name
          # the people that hold the posts and are carried for none of them
          def read_sasb(page)
            row = row_of("sasb", "IEEE SA Standards Board", page)
            state_unit(row, page)
            state_parent(row, page, established_by(page))
            read_committee_links(page)
            add_page("sasb", page)
            set_aside_rosters(page)
          end

          # The standing committees the page of the Board states, one row per
          # page it states them at
          def read_committee_links(page)
            self.class.committee_pages_in(page).each do |url|
              slug = url[COMMITTEE_SLUG, 1]
              row_of(slug, "Standing Committee", page)
              add_page(slug, page)
            end
          end

          # A parent a page states, where it states one
          def state_parent(row, page, parent)
            return unless parent

            row["parent"] = parent
            row["parent_page"] = page.url.to_s
          end

          # The page of one standing committee: the committee its breadcrumb
          # states, the Board its breadcrumb states it under, and the roster
          # it states
          def read_committee(page)
            slug = page.url.to_s[COMMITTEE_SLUG, 1]
            row = row_of(slug, "Standing Committee", page)
            state_unit(row, page)
            row["parent"] = { "unit" => "sasb" }
            row["parent_page"] = page.url.to_s
            add_page(slug, page)
            set_aside_rosters(page)
          end

          # The listing of the Industry Connections: the activities it states
          # as current, one row per link, and the ones it states as closed,
          # which the reading sets aside
          def read_activities(page)
            document_of(page).xpath(ANCHORS).each do |link|
              read_activity_link(link, page)
            end
            set_aside_closed_activities(page)
          end

          # One link the listing states: the activity it names where it names
          # a current activity
          def read_activity_link(link, page)
            slug = link["href"].to_s[ACTIVITY_SLUG, 1]
            return unless slug

            stated = text_of(link).match(NAMED)
            row = row_of(slug, "Industry Connections Activity", page)
            name(row, stated ? stated[:name] : text_of(link), page)
            acronym(row, stated[:acronym], page) if stated
            add_page(slug, page)
          end

          # The activities the listing states as closed, which the reading
          # carries none of
          def set_aside_closed_activities(page)
            closed = document_of(page).xpath(ANCHORS)
              .count { |link| link["href"].to_s[CLOSED_SLUG, 1] }
            set_aside!(page, nil, count: closed,
                                  note: "the closed activities the listing " \
                                        "states, carried by no record of " \
                                        "this reading")
          end

          # The site of the 802 committee: the committee its page states, the
          # groups its listing states under it, and the officers and the
          # listings it states that the reading carries none of
          def read_lmsc(page)
            row = row_of("lmsc", "LAN/MAN Standards Committee", page)
            named = lmsc_of(page)
            name(row, named[:name], page)
            acronym(row, named[:acronym], page)
            add_page("lmsc", page)
            read_groups(page)
            set_aside_unstated(page)
          end

          # The rows the site of the 802 committee states that the reading
          # carries none of: the officers it names and the listings it states
          # at pages it does not follow
          def set_aside_unstated(page)
            set_aside!(page, "posts-and-officers", note: POSTS_NOTE)
            set_aside_unfollowed(page, "802SC.shtml",
                                 "the standing committees of the 802 " \
                                 "committee, published at a page this " \
                                 "reading does not follow")
            set_aside_unfollowed(page, "NADots.shtml",
                                 "the hibernating and disbanded groups the " \
                                 "site states at a page this reading does " \
                                 "not follow")
          end

          # The groups the listing of the 802 committee states: one row per
          # group, the designation and the name the item states, under the
          # committee the heading states them of
          def read_groups(page)
            listing = document_of(page).xpath(GROUP_LISTING).first
            return unless listing

            listing.xpath(".//li").each { |item| read_group_row(item, page) }
          end

          # One item of the listing of the 802 committee: the group it states
          # where it states one
          def read_group_row(item, page)
            href = item.xpath(".//a[@href]").first&.[]("href").to_s
            return unless href.match?(GROUP_HREF)

            stated = text_of(item).match(GROUPED)
            return unless stated

            group_row_of(stated, page)
          end

          # A group the listing states, the designation and the name it
          # states it by
          def group_row_of(stated, page)
            slug = stated[:designation].downcase
            row = row_of(slug, group_kind_of(stated[:name]), page)
            name(row, stated[:name], page)
            designation(row, Ieee::PROJECT, stated[:designation], page)
            state_parent(row, page, { "unit" => "lmsc" })
            add_page(slug, page)
          end

          # The kind of a group of the 802 committee, in the words its
          # listing states it by: a working group where the name states
          # Working Group, a technical advisory group where it states TAG
          def group_kind_of(group_name)
            if group_name.match?(/Working[[:space:]]+Group\z/)
              "Working Group"
            else
              "Technical Advisory Group"
            end
          end

          # The committee the 802 site states itself by: the name and the
          # short form its introduction states
          def lmsc_of(page)
            stated = text_of_paragraphs(page).join(" ")
              .match(/IEEE[[:space:]]802[[:space:]]
                      (?<name>LAN\/MAN[[:space:]]Standards[[:space:]]Committee)
                      [[:space:]]*\((?<acronym>LMSC)\)/x)
            { name: "IEEE 802 #{stated[:name]}", acronym: stated[:acronym] }
          end

          # A parent the page of the Board states: the body it states the
          # Board was established and appointed by
          def established_by(page)
            stated = document_of(page).xpath("//p")
              .map { |node| text_of(node) }.join(" ").match(APPOINTED)
            return unless stated

            { "organization" => { "name" => stated[:name],
                                  "abbreviation" => stated[:abbreviation] } }
          end

          # What a page states the unit a row holds by: the name and the
          # short form the last item of its breadcrumb states, with the word
          # About the the site states before it dropped, and the short form
          # its heading states where the breadcrumb states none
          def state_unit(row, page)
            named = breadcrumb_named(page)
            name(row, named[:name], page)
            if named[:acronym]
              acronym(row, named[:acronym], page)
            elsif (stated = headings_of(page).find do |text|
              text.match?(NAMED)
            end)
              acronym(row, stated.match(NAMED)[:acronym], page)
            end
          end

          # The unit a page states itself by, as the last item of its
          # breadcrumb states it: the word About the the site states before
          # the name dropped where it states none
          def breadcrumb_named(page)
            items = document_of(page).xpath(BREADCRUMB)
              .map { |item| text_of(item) }
            stated = items.last.to_s.match(NAMED)
            return { name: stated[:name], acronym: stated[:acronym] } if stated

            { name: items.last.to_s.sub(/\AAbout the\s+/, "").strip,
              acronym: nil }
          end

          # The headings a page states its unit by, in the order it states
          # them: the heading of its own where it states one, and the heading
          # of the page where it does not
          def headings_of(page)
            document_of(page).xpath(HEADING).map { |node| text_of(node) }
              .reject(&:empty?)
          end

          def name(row, text, page)
            return if row["names"].any? { |held| held["text"] == text }

            row["names"] << { "text" => text }
            row["name_page"] = page.url.to_s
          end

          # A short form a page states, once, beside the identifier scheme the
          # body gives it
          def acronym(row, notation, page)
            designation(row, Ieee::ACRONYM, notation, page)
          end

          # An identifier a page states, once, beside the scheme the body
          # gives it
          def designation(row, scheme, notation, page)
            return if row["identifiers"].any? do |identifier|
              identifier["notation"] == notation
            end

            row["identifiers"] << { "scheme" => scheme,
                                    "notation" => notation }
            row["identifier_page"] = page.url.to_s
          end

          def add_page(slug, page)
            row = @rows[slug]
            row["pages"] << page.url.to_s unless
              row["pages"].include?(page.url.to_s)
          end

          # The roster rows a page states: counted, named with the people that
          # hold the posts and carried for none of them, and the program
          # representatives the page of the Board states beside them
          def set_aside_rosters(page)
            set_aside_counted(page, ROSTER, POSTS_NOTE)
            set_aside_counted(
              page, REPRESENTATIVES,
              "the program representatives the page states, named with the " \
              "people that hold the posts and carried for none of them"
            )
          end

          # The rows a selector finds on a page, counted where the page
          # states any
          def set_aside_counted(page, selector, note)
            rows = document_of(page).xpath("#{selector}//tr[td]").length
            return unless rows.positive?

            set_aside!(page, "posts-and-officers", count: rows, note: note)
          end

          # A listing a page states at an address the reading does not follow
          def set_aside_unfollowed(page, path, note)
            link = document_of(page).xpath(ANCHORS)
              .find { |node| node["href"].to_s.end_with?(path) }
            return unless link

            set_aside!(page, nil, note: note)
          end

          # A row the reading sets aside, counted with the rows of its page
          # that state the same thing
          def set_aside!(page, klass, count: 1, note: nil)
            entry = set_aside_entry_of(page, klass, note)
            entry["count"] += count
            entry
          end

          # The entry of a page a row is counted with, held where the page
          # states it already
          def set_aside_entry_of(page, klass, note)
            found = @set_aside.find do |held|
              held.values_at("page", "class", "note") ==
                [page.url.to_s, klass, note]
            end
            return found if found

            entry = { "page" => page.url.to_s, "class" => klass,
                      "count" => 0, "note" => note }
            @set_aside << entry
            entry
          end

          # The paragraphs a page states, in the order it states them
          def text_of_paragraphs(page)
            document_of(page).xpath("//p").map { |node| text_of(node) }
              .reject(&:empty?)
          end

          # The text of a node as the page states it, with the whitespace run
          # together; empty where the page states none
          def text_of(node)
            node.text.gsub(/[[:space:]\u00A0]+/, " ").strip
          end

          def document_of(page)
            self.class.document_of(page)
          end
        end
      end
    end
  end
end
