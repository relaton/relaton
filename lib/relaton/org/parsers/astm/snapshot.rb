# frozen_string_literal: true

require "digest"
require "moxml"
require "uri"

module Relaton
  module Org
    module Parsers
      class Astm
        # One reading of the pages a run fetched: what each page stated about
        # the committees and the subcommittees of ASTM International, gathered
        # by the designation ASTM gives each, and the pages each was read from
        # with when they were fetched and the digest of what they held.
        #
        # The site renders the body of a page after the shell and streams it
        # into a hidden div, so a page states its facts in the div and states
        # the class of page it is by its address, and the reading reads each
        # class where the site states it: the committees on the listing, the
        # formation and the pages of the facts of a committee on its page, the
        # scope on the page the committee page links to, the subcommittees on
        # the listing the committee page links to, and a subcommittee on its
        # page. What a page stated first stands where another page states it
        # again; the digest of what a page held identifies it wherever a record
        # cites it.
        class Snapshot
          # The streamed content of a page, which the site renders into a
          # hidden div after the shell
          STREAM = "//div[@id='S:0']"

          # The address of each class of page the reading reads: the listing
          # of the committees, the page of one committee, the page of its
          # scope, the listing of its subcommittees and the page of one
          # subcommittee. The listing is a committee page whose address ends
          # in the word all, so the listing is read first
          LISTING_URL = %r{/technical-committees/committee-all\z}
          COMMITTEE_URL = %r{/technical-committees/committee-[a-z0-9]+\z}
          SCOPE_URL =
            %r{/technical-committees/committee-[a-z0-9]+/scope-[a-z0-9]+\z}
          SUBCOMMITTEES_URL = %r{/technical-committees/committee-[a-z0-9]+
                                  /subcommittee-[a-z0-9]+\z}x
          SUBCOMMITTEE_URL = %r{/technical-committees/committee-[a-z0-9]+
                                 /subcommittee-[a-z0-9]+
                                 /jurisdiction-[a-z0-9]+\z}x

          # The links a page states the pages of a reading by
          COMMITTEE_HREF = %r{/technical-committees/committee-[a-z0-9]+\z}
          COMMITTEE_ALL = %r{/technical-committees/committee-all\z}
          SCOPE_HREF =
            %r{/technical-committees/committee-[a-z0-9]+/scope-[a-z0-9]+\z}
          SUBCOMMITTEES_HREF = %r{/technical-committees/committee-[a-z0-9]+
                                  /subcommittee-[a-z0-9]+\z}x
          SUBCOMMITTEE_HREF = %r{/technical-committees/committee-[a-z0-9]+
                                 /subcommittee-[a-z0-9]+
                                 /jurisdiction-[a-z0-9]+\z}x

          # The elements a page states a unit's facts in, each read from the
          # streamed content: the anchors of a listing, the heading a page
          # states its unit by, the overview a committee page states its
          # formation in, and the block a scope page states the scope in
          ANCHORS = "#{STREAM}//a[@href]".freeze
          HEADING = "//h2[@data-testid = 'title']"
          OVERVIEW = "#{STREAM}//div[contains(@class, 'committeePage_" \
                     "committeeOverview')]".freeze
          SCOPE_BLOCK =
            "#{STREAM}//h4[normalize-space(.) = 'Committee Scope']" \
            "/following-sibling::div[1]".freeze

          # A unit as the listing prints it: the designation, then a dash, then
          # the name
          LISTED = /\A(?<designation>[A-Z]\d{2}(?:\.\d{2})*)
                    (?:[[:space:]]+-[[:space:]]+(?<name>.+))?\z/xm

          # A unit as a subcommittee listing prints it: the designation, then
          # the name
          ITEM = /\A(?<designation>[A-Z]\d{2}(?:\.\d{2})*)
                  (?:[[:space:]]+(?<name>.+))?\z/xm

          # A unit as its own page states it in the heading: the word it
          # states the kind by, the designation, and the name after on
          TITLED = /\A(?:Committee|Subcommittee)[[:space:]]+
                   (?<designation>[A-Z]\d{2}(?:\.\d{2})*)
                   (?:[[:space:]]+on[[:space:]]+(?<name>.+))?\z/xm

          # The heading a scope page states the committee it is of by
          SCOPED = /\ACommittee[[:space:]]
                   (?<designation>[A-Z]\d{2}(?:\.\d{2})*)
                   [[:space:]]+Scope\z/x

          # The sentence a committee page states the year a committee was
          # formed in
          FORMED = /was formed in[[:space:]]+(?<year>\d{4})/

          attr_reader :at, :rows

          #
          # @param pages [Array<Relaton::Org::Parsers::Astm::Page>] the pages
          #   of the reading, in the order they were read
          # @param at [String] when the pages were fetched
          def initialize(pages, at:)
            @at = at
            @pages = pages
            @sources = {}
            @rows = {}
            @listing = nil
            pages.each { |page| read(page) }
          end

          #
          # The page the reading read the listing of the committees from,
          # which states the units the reading holds
          #
          # @return [Relaton::Org::Parsers::Astm::Page, nil]
          def listing
            @listing
          end

          #
          # The digest of what the listing held, which identifies the reading
          # wherever a record cites it
          #
          # @return [String]
          def sha256
            if @listing
              Digest::SHA256.hexdigest(@listing.content.to_s)
            else
              Digest::SHA256.hexdigest(@pages.map(&:content).join)
            end
          end

          #
          # The listing as the source of the facts the pair of snapshots
          # infers
          #
          # @return [Relaton::Org::Unit::Source, nil]
          def source
            @listing && source_of(@listing)
          end

          class << self
            #
            # The anchors of a page that link to the pages of the kind the
            # pattern names, except the ones the except pattern names
            #
            # @param page [Relaton::Org::Parsers::Astm::Page]
            # @param pattern [Regexp] the address the links carry
            # @param except [Regexp, nil] the address the links carry not
            # @return [Array<Moxml::Element>]
            def links_of(page, pattern, except: nil)
              document_of(page).xpath(ANCHORS).select do |link|
                href = link["href"].to_s
                href.match?(pattern) && !(except && href.match?(except))
              end
            end

            #
            # The committee pages a listing links to, in the order it states
            # them
            #
            # @param listing [Relaton::Org::Parsers::Astm::Page]
            # @return [Array<String>]
            def committee_pages_in(listing)
              links_of(listing, COMMITTEE_HREF, except: COMMITTEE_ALL)
                .map { |link| address_of(listing, link) }.uniq
            end

            #
            # The pages of the scope and of the subcommittees a committee page
            # links to, as the page states them
            #
            # @param committee_page [Relaton::Org::Parsers::Astm::Page]
            # @return [Hash{Symbol => String}]
            def links_in(committee_page)
              { scope: first_address(committee_page, SCOPE_HREF),
                subcommittees: first_address(committee_page,
                                             SUBCOMMITTEES_HREF) }
            end

            #
            # The subcommittee pages a subcommittee listing links to, in the
            # order it states them
            #
            # @param subcommittee_listing [Relaton::Org::Parsers::Astm::Page]
            # @return [Array<String>]
            def jurisdiction_pages_in(subcommittee_listing)
              links_of(subcommittee_listing, SUBCOMMITTEE_HREF)
                .map do |link|
                  address_of(subcommittee_listing, link)
                end.uniq
            end

            #
            # The address a page states a link by, as the page's own address
            # resolves it
            #
            # @param page [Relaton::Org::Parsers::Astm::Page]
            # @param link [Moxml::Element]
            # @return [String]
            def address_of(page, link)
              URI.join(page.url.to_s, link["href"]).to_s
            end

            #
            # The root of a page, which every selector is read from: a
            # relative selector read from the document itself finds nothing,
            # and the same selector read from its root finds what a page
            # states
            #
            # @param page [Relaton::Org::Parsers::Astm::Page]
            # @return [Moxml::Element]
            def document_of(page)
              Moxml.new.parse_html(page.content.to_s).root
            end

            private

            def first_address(page, pattern)
              link = links_of(page, pattern).first
              address_of(page, link) if link
            end
          end

          private

          attr_reader :pages

          # What a page states, by the class of page its address names
          def read(page)
            case page.url.to_s
            when LISTING_URL then read_listing(page)
            when COMMITTEE_URL then read_committee(page)
            when SCOPE_URL then read_scope(page)
            when SUBCOMMITTEES_URL then read_subcommittees(page)
            when SUBCOMMITTEE_URL then read_subcommittee(page)
            end
          end

          # The listing: one row per committee, the designation and the name
          # the anchor states
          def read_listing(page)
            @listing ||= page
            self.class.links_of(page, COMMITTEE_HREF,
                                except: COMMITTEE_ALL).each do |link|
              stated = listed_of(text_of(link), LISTED)
              next unless stated

              row = row_of(stated[:designation], TERMS[:committee])
              add_source(row, page)
              designate(row, stated[:designation])
              name(row, stated[:name])
            end
          end

          # The page of one committee: the designation and the name its
          # heading states, and the year it was formed in, which the overview
          # states
          def read_committee(page)
            stated = stated_heading(page)
            return unless stated

            row = row_of(stated[:designation], TERMS[:committee])
            add_source(row, page)
            designate(row, stated[:designation])
            name(row, stated[:name])
            form(row, page)
          end

          # The page of the scope of one committee: the committee its heading
          # states, and the scope the block under Committee Scope states
          def read_scope(page)
            stated = text_of(at_xpath(page, HEADING))&.match(SCOPED)
            return unless stated

            row = row_of(stated[:designation], TERMS[:committee])
            add_source(row, page)
            designate(row, stated[:designation])
            scope(row, page)
          end

          # The listing of the subcommittees of one committee: one row per
          # subcommittee, the designation the anchor states and the name the
          # item states beside it
          def read_subcommittees(page)
            self.class.links_of(page, SUBCOMMITTEE_HREF).each do |link|
              stated = listed_of(text_of(link.parent), ITEM)
              next unless stated

              row = row_of(stated[:designation], TERMS[:subcommittee])
              add_source(row, page)
              designate(row, stated[:designation])
              name(row, stated[:name])
            end
          end

          # The page of one subcommittee: the designation and the name its
          # heading states
          def read_subcommittee(page)
            stated = stated_heading(page)
            return unless stated

            row = row_of(stated[:designation], TERMS[:subcommittee])
            add_source(row, page)
            designate(row, stated[:designation])
            name(row, stated[:name])
          end

          # A row of the reading, made where the reading meets the unit first,
          # with the facts no page states yet empty
          def row_of(designation, kind)
            slug = designation.downcase
            @rows[slug] ||= { "slug" => slug, "kind" => kind, "sources" => [] }
          end

          # A designation a page states, once: the page that stated it first
          # stands
          def designate(row, designation)
            row["designation"] ||= designation
          end

          # A name a page states, once: the page that stated it first stands
          def name(row, name)
            return if row["name"] || name.to_s.empty?

            row["name"] = name
          end

          # The year a committee page states its committee was formed in
          def form(row, page)
            return if row["formed"]

            formed = text_of(at_xpath(page, OVERVIEW))&.[](FORMED, :year)
            return unless formed

            row["formed"] = formed
          end

          # The scope a scope page states
          def scope(row, page)
            return if row["scope"]

            block = at_xpath(page, SCOPE_BLOCK)
            return unless block

            row["scope"] = text_of(block)
          end

          # The unit a page states in its heading: the designation and the
          # name after on, where the heading states one
          def stated_heading(page)
            stated = text_of(at_xpath(page, HEADING))&.match(TITLED)
            return nil unless stated

            { designation: stated[:designation], name: stated[:name] }
          end

          # A unit as a listing states it: the designation, then the name where
          # it states one
          def listed_of(text, pattern)
            stated = text&.match(pattern)
            return nil unless stated

            { designation: stated[:designation], name: stated[:name] }
          end

          # The first node a selector finds on a page
          def at_xpath(page, xpath)
            self.class.document_of(page).xpath(xpath).first
          end

          # A page held as a source of a row, once
          def add_source(row, page)
            source = source_of(page)
            return if row["sources"].any? { |held| held.page == source.page }

            row["sources"] << source
          end

          def source_of(page)
            @sources[page.url] ||= Unit::Source.new(
              feed: feed_of(page), page: page.url.to_s, at: at,
              sha256: Digest::SHA256.hexdigest(page.content.to_s)
            )
          end

          # The name of a page's feed: the class of page the site publishes by
          # its address
          def feed_of(page)
            case page.url.to_s
            when LISTING_URL then FEED
            when COMMITTEE_URL then PAGE
            when SCOPE_URL then SCOPE
            when SUBCOMMITTEES_URL then SUBCOMMITTEES
            when SUBCOMMITTEE_URL then SUBCOMMITTEE
            end
          end

          # The text of a node as the page states it, with the whitespace run
          # together; nil where the page states no node
          def text_of(node)
            return nil unless node

            node.text.gsub(/[[:space:]]+/, " ").strip
          end
        end
      end
    end
  end
end
