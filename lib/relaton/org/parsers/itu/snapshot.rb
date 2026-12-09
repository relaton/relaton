# frozen_string_literal: true

require "digest"
require "moxml"

module Relaton
  module Org
    module Parsers
      class Itu
        # One reading of the pages a run fetched: what each page stated about
        # the
        # units of a sector, gathered by unit, and the digest of what the
        # reading
        # held, which identifies the snapshot wherever a record cites it.
        #
        # A page states a fact in its own words and the reading keeps them: the
        # acronym as the page prints it, the title as it prints it, and the
        # period
        # as it names it. Where a page writes an invisible editorial mark
        # inside a
        # designation, the zero-width space its publisher writes, the mark is
        # not
        # part of the designation and is dropped; nothing else is cleaned. A
        # post
        # whose title no vocabulary holds is set aside with a count, because a
        # post is recorded with a role the vocabularies support or not at all,
        # and
        # a unit whose kind no vocabulary holds is stated as the page states it
        # and reported by the record. A row of a structure table states its
        # kind in a word the vocabularies hold, so the row whose word none
        # holds is a heading of a section of the table, which names no unit,
        # and is set aside with the rest.
        class Snapshot
          # One unit as the pages state it: its designations, its names, one
          # status per period that states it, its parents, its posts, its
          # scope,
          # its events, and the pages each was read from
          Row = Struct.new(:slug, :kind, :designations, :names, :statuses,
                           :parents, :posts, :scopes, :events, :sources,
                           keyword_init: true)

          # The acronym a page prints in parentheses beside the words it
          # expands: the
          # last group it prints, because a title states words in parentheses
          # too,
          # as the words a focus group works on. The dash is what a page
          # separates a
          # designation from its title by
          ACRONYM = /\(([^()]+)\)/
          SEPARATOR = /[[:space:]]+[-–][[:space:]]+/

          # The letters a question states its kind by, and the letters a
          # working party does: the questions are the units under the working
          # party the rows before them state, and every other row of a
          # structure table stands on its own
          QUESTION_LETTERS = "Q"
          WORKING_PARTY_LETTERS = "WP"

          # The study groups a designation names in its own letters, where it
          # states the ones it is a group of: a regional group states the study
          # group it is of (SG15RG-AFR) and a joint group the study groups it
          # coordinates where it names them
          STUDY_GROUPS_IN_DESIGNATION = /SG(\d+)/

          # The shared concepts of the kinds a structure table states a unit of
          # the study groups its designation names, and of the sector where it
          # names none: a regional group, which states the study group it is of
          # in its acronym, and a joint coordination group, which the sector
          # constitutes where no acronym names a study group of it
          NAMED_PARENT_KINDS = %w[regional-group coordination-group].freeze

          # The number a study group has, in the acronym one period prints for
          # it
          # and in the name another prints for the same unit
          STUDY_GROUP_NUMBER = /\A(?:SG\s*(\d+)|Study Group[[:space:]](\d+))\z/

          # The study group a study group's page states it is of, and the
          # period
          # it states, in the link its breadcrumb makes to the study group's
          # page
          GROUP_PAGE = %r{studygroups/(\d{4}-\d{4})/(\d+)/}

          # The two mergers ITU states, in the words of the two pages that
          # state
          # them: the SG 9 page names the assembly that
          # consolidated two study groups and the period it consolidated them
          # for,
          # and dates nothing; the SG 17 history page dates the merger TSAG
          # agreed
          # to and names no period
          CONSOLIDATION = Regexp.new(
            "(?<decided>WTSA-\\d+) consolidated ITU-T SG(?<first>\\d+) " \
            "with ITU-T SG(?<second>\\d+) into new ITU-T SG(?<into>\\d+)",
          )
          AGREEMENT = Regexp.new(
            "In (?<date>\\d{4}), (?<decided>TSAG) agreed to merge Study " \
            "Groups (?<first>\\d+) and (?<second>\\d+) to form Study " \
            "Group (?<into>\\d+)",
          )

          # The months a focus group page states: one in operation since a
          # month,
          # and one established and terminated in the months it names
          IN_OPERATION = /in operation since (?<since>\d{4}-\d{2})/
          CONCLUDED_GROUP = Regexp.new(
            "Established:?[[:space:]]*(?<from>\\d{4}-\\d{2}); " \
            "Terminated:?[[:space:]]*(?<to>\\d{4}-\\d{2})",
          )

          # The zero-width space the pages write inside a designation
          EDITORIAL_MARK = "​"

          # The markup the pages are read by, each read from the node it states
          # something of: a whole page, or one row or one item of it
          GROUP_LINKS = './/a[contains(@href,"studygroups/")]' \
                        '[contains(@href,"/Pages/default.aspx")]'
          TERMINATED_TABS = './/li/a[contains(., "Terminated")]'
          TERMINATED_LINKS = './/div[@id="%<id>s"]//li/a'
          RELATED_LINKS = './/div[@id="tab1"]//li/a'
          STRUCTURE_TABLE = './/table[.//th[normalize-space(.)="ACRONYM"]]'
          TITLE_SPAN = './/span[contains(@id,"lblQuestion69")]'
          WORKING_PARTY_LINKS = './/a[contains(@href,"/go/ITU-R/wp")]'
          PERSON_ROWS = './/tr[td[.//span[contains(@id,"lblFName")]]]'
          PERSON_NAMES = './/span[contains(@id,"lblFName") or ' \
                         'contains(@id,"lblLName")]'
          POST_SPAN = './/span[contains(@id,"lblTitle")]'
          PERIOD_HEADINGS = './/h1[contains(.,"Study Period")]'
          PERIOD_STATEMENTS = './/h1[contains(.,"Study Period")] | ' \
                              './/a[contains(., "study period")]'
          RESPONSIBILITY = './/p[starts-with(normalize-space(.),"ITU")]'
          MERGER_TEXT = './/*[contains(text(),"consolidated") or ' \
                        'contains(text(),"agreed to merge")]'
          FOCUS_GROUP_CELLS = ".//table//td"
          FOLLOWING_ROW = "following-sibling::tr[1]"
          EMPHASIS = ".//em"
          TITLES = './/a[contains(@href,"/focusgroups/")]'
          CONCLUDED_ITEMS = './/li[.//em[contains(.,"Established")]]'
          DISBANDED_MODULES = './/div[contains(@class,"module-caps")][h2]'
          DISBANDED_HEADINGS = "./h2"
          DISBANDED_ITEMS = ".//ul/li/a"
          DISBANDED_PARAGRAPHS = ".//p"
          RADIO_GROUP_LINKS = './/a[contains(@href,"/go/ITU-R/sg")]'
          LINK_LINES = ".//strong/text()"
          PAGE_HEADINGS = ".//h1"
          FOCUS_GROUP_LETTERS = "FG-"

          STUDY_GROUP_KIND = "Study Group"
          JOINT_TASK_GROUP = "Joint Task Group"

          attr_reader :at, :sector, :period, :set_aside, :sha256

          #
          # @param pages [Hash{Symbol =>
          # Array<Relaton::Org::Parsers::Itu::Page>}]
          #   the pages by the class of page
          # @param at [String] when the pages were fetched
          # @param sector [String] the register the pages state units of
          def initialize(pages, at:, sector:)
            @at = at
            @sector = sector
            @rows = {}
            @set_aside = []
            @period = @earlier = nil
            @sources = {}
            @pages = pages.values.flatten.compact
            @sha256 = Digest::SHA256.hexdigest(@pages.map(&:content).join)
            @pages.each { |page| source_of(page) }
            read_pages(pages)
          end

          #
          # The units the reading states, in the order the pages stated them
          #
          # @return [Array<Relaton::Org::Parsers::Itu::Snapshot::Row>]
          def rows
            @rows.values
          end

          #
          # The sources of the pages the reading held, for a record that states
          # a
          # fact no single page states
          #
          # @return [Array<Relaton::Org::Unit::Source>]
          def sources
            @sources.values
          end

          #
          # Where the reading was made, for a record that cites it
          #
          # @return [String, nil]
          def page
            @pages.first&.url
          end

          #
          # The reading itself as the source of a fact no page states, which
          # the
          # digest of what it held identifies
          #
          # @return [Relaton::Org::Unit::Source]
          def reading_source
            Unit::Source.new(feed: "#{sector}-pages", at: at, sha256: sha256)
          end

          private

          def read_pages(pages)
            read_structures_of(pages)
            read_histories_of(pages)
          end

          # The pages that state what the units of a period are and what holds
          # under each of them
          def read_structures_of(pages)
            read_indexes(pages.fetch(:index, []))
            read_structures(pages.fetch(:structures, []))
            read_managements(pages.fetch(:managements, []))
            read_mandates(pages.fetch(:mandates, []))
          end

          # The pages that state what happened to a unit, and the groups a
          # sector
          # has disbanded
          def read_histories_of(pages)
            read_histories(pages.fetch(:histories, []))
            read_focus_groups(pages.fetch(:focus_groups, []))
            read_concluded(pages.fetch(:concluded, []))
            read_disbanded(pages.fetch(:disbanded, []))
            merge_terminated_changes
            split_reused_designations
          end

          # A designation a sector states for a unit its structure
          # constitutes and for a unit a disbanded list concludes names two
          # units, and two units never share one register URI: the URI of each
          # carries the year of the first assignment its pages state for it,
          # and each record keeps the designation as its identifier. The facts
          # a period states belong to the unit the structure constitutes, and
          # the facts no page dates to the unit the list concluded
          def split_reused_designations
            @rows = @rows.each_with_object({}) do |(slug, row), units|
              pair = reused_pair_of(row, slug) || [row]
              pair.each { |unit| units[unit.slug] = unit }
            end
          end

          # The two units one designation names, where a disbanded list
          # concludes a unit a structure also constitutes, and nil where it
          # names one
          def reused_pair_of(row, slug)
            constituted = constituted_of(row)
            return nil unless reused?(row, constituted)

            years = years_of(constituted.first[:period])
            return nil if years.compact.uniq.length < 2

            [reused_row_of(row, slug, years.first, constituted.first),
             reused_row_of(row, slug, years.last, undated_of(row))]
          end

          # Whether one designation names a unit a structure constitutes and a
          # unit a list concluded
          def reused?(row, constituted)
            !constituted.empty? && constituted.length != row.statuses.length
          end

          # The assignments a period states, which are the ones a structure
          # constitutes a unit in
          def constituted_of(row)
            row.statuses.select { |entry| entry[:period] }
          end

          # The assignment no page dates, which a list that concludes a unit
          # states
          def undated_of(row)
            row.statuses.find { |entry| entry[:period].nil? }
          end

          # The years that tell the two units one designation names apart: the
          # first year of the period that constitutes one of them, and the first
          # year of the period the sector states before it, which constituted
          # the other
          def years_of(period)
            [year_of(period), year_of(@earlier)]
          end

          # One of the two units a reused designation names, from the assignment
          # that states it: one a period states, with the names, the posts and
          # the scope a period states, or one no page dates, with the rest
          def reused_row_of(row, slug, year, assignment)
            dated = !assignment[:period].nil?
            facts = reused_facts_of(row, dated)
            Row.new(facts.merge(slug: "#{slug}-#{year}", kind: row.kind,
                                designations: row.designations,
                                parents: row.parents, sources: row.sources))
          end

          # The facts of one of the two units a reused designation names, by
          # whether a page dates them
          def reused_facts_of(row, dated)
            {
              names: stated_of(row.names, dated) { |entry| entry[:period] },
              statuses: stated_of(row.statuses, dated) do |entry|
                entry[:period]
              end,
              events: stated_of(row.events, dated) { |entry| entry[:date] },
              posts: dated ? row.posts : [], scopes: dated ? row.scopes : []
            }
          end

          # The facts of a unit that a page dates or dates not, by whether the
          # field that dates them states one
          def stated_of(facts, dated, &)
            facts.select { |entry| dated == !yield(entry).nil? }
          end

          # A unit whose merger a page states carries that event and not the
          # change of state the list that terminates it states: the merger is
          # the
          # change, and it names who decided it and what it formed
          def merge_terminated_changes
            @rows.each_value do |row|
              merged = row.events.any? { |entry| entry[:type] == MERGER }
              next unless merged

              row.events.reject! do |entry|
                entry[:type] == STATE_CHANGE && entry[:date].nil?
              end
            end
          end

          # The study groups page of a period: the period it states, the study
          # groups it constitutes for it, the ones it terminates, and the
          # groups
          # related to the sector that are units of it. A study group of the
          # period
          # is a link to a study group's page of that period, which is also how
          # the
          # page tells one from the study group it terminated, whose link it
          # keeps
          # to the page of the period that constituted it. The page dates no
          # change
          # of status, so the assignment of a period is dated by the years of
          # the
          # period and the assignment of a terminated group by nothing
          def read_indexes(list)
            list.each do |page|
              doc = document_of(page)
              stated = periods_of(doc)
              @period ||= stated.first
              @earlier ||= stated[1]
              period = stated.first || @period
              read_study_groups(doc, period, page)
              read_terminated(doc, period, page)
              read_related(doc, period, page)
            end
          end

          # The study groups the page constitutes for the period it states
          def read_study_groups(doc, period, page)
            study_groups_of(doc, period).each do |designation|
              slug = study_group_of(designation[:acronym])
              next unless slug

              row = row_of(slug, STUDY_GROUP_KIND, page)
              designate(row, designation[:acronym], page)
              name(row, designation[:title], period, page)
              parent(row, SECTOR, page)
              state(row, ACTIVE, period, page)
            end
          end

          # The study groups the page states the period terminates, which it
          # dates
          # not: the assignment carries the period and no interval
          def read_terminated(doc, period, page)
            terminated_list_of(doc).each do |link|
              stated = designation_of(text_of(link))[:acronym]
              slug = study_group_of(stated) || slug_of(stated)
              next unless slug && !slug.empty?

              terminated_row_of(slug, stated, period, page)
            end
          end

          # The row of a study group a terminated list names: designated as the
          # list names it, concluded for the period and not dated
          def terminated_row_of(slug, stated, period, page)
            row = row_of(slug, STUDY_GROUP_KIND, page)
            designate(row, stated, page, acronym: false)
            name(row, stated, period, page)
            parent(row, SECTOR, page)
            state(row, CONCLUDED, period, page, dated: false)
            event(row, { type: STATE_CHANGE, certainty: STATED }, page)
          end

          # The groups related to the sector that are units of it, which the
          # page
          # states no status of: the reading infers the status, and says so
          def read_related(doc, period, page)
            related_units_of(doc).each do |designation|
              acronym = designation[:acronym]
              row = row_of(slug_of(acronym), designation[:words], page)
              designate(row, acronym, page)
              name(row, designation[:words], period, page)
              parent(row, SECTOR, page)
              state(row, ACTIVE, period, page, certainty: INFERRED)
            end
          end

          # The list of terminated study groups: the tab whose label states it,
          # which
          # is the page's own word for what the list holds. A page of the other
          # sector states no such tab, and its tabs list pages and not units
          def terminated_list_of(doc)
            label = doc.xpath(TERMINATED_TABS).first
            id = label && label["href"].to_s.delete_prefix("#")
            return [] unless id && !id.empty?

            doc.xpath(format(TERMINATED_LINKS, id: id))
          end

          # The study groups a study groups page constitutes for the period it
          # states,
          # each as its link states it: ITU-T links a study group to a page of
          # the
          # period, and prints its acronym and its title on either side of a
          # dash;
          # ITU-R links it to a short path, and prints its designation and then
          # the
          # title of its work on the line after
          def study_groups_of(doc, period)
            links = doc.xpath(GROUP_LINKS).select do |link|
              link["href"].to_s.include?("/#{period}/")
            end
            designations = links.map { |link| designation_of(text_of(link)) }
            designations + doc.xpath(RADIO_GROUP_LINKS).filter_map do |link|
              radio_group_in(link)
            end
          end

          # A study group as the ITU-R study groups page states it in one link
          def radio_group_in(link)
            lines = link.xpath(LINK_LINES).map do |node|
              text_of(node)
            end.reject(&:empty?)
            designation = lines.empty? ? {} : designation_of(lines.first)
            return nil unless study_group_of(designation[:acronym])

            designation.merge(title: lines.length > 1 ? lines.last : nil)
          end

          # The structure of one study group: the table the lists application
          # states the working parties of a study group and the questions under
          # them in, where the page holds that table, and the working parties a
          # study group's own page lists where it holds those
          def read_structures(list)
            list.each do |page|
              doc = document_of(page)
              group, period = group_of(doc)
              next unless group

              table = doc.xpath(STRUCTURE_TABLE).first
              if table
                next structure_rows_of(table, group, period || @period, page)
              end

              read_working_parties(doc, group, period || @period, page)
            end
          end

          # The working parties a study group's own page lists, each under that
          # study group and for the period the page states or the reading holds
          def read_working_parties(doc, group, period, page)
            working_parties_of(doc).each do |designation|
              next unless designation[:acronym]

              row = working_party_row_of(designation, group, page)
              name(row, designation[:title], period, page)
              state(row, ACTIVE, period, page)
            end
          end

          # The working parties a study group's own page lists
          def working_parties_of(doc)
            doc.xpath(WORKING_PARTY_LINKS).map do |link|
              designation_of(text_of(link))
            end
          end

          # The row of a working party a study group's page states, under that
          # study group
          def working_party_row_of(designation, group, page)
            acronym = designation[:acronym]
            row = row_of(slug_of(acronym),
                         kind_of(designation[:words], acronym), page)
            designate(row, acronym, page)
            parent(row, group, page)
            row
          end

          # A structure table: a row that states a working party, the rows that
          # link to a question text after it, and the rows of the other groups
          # the table lists, each read where the vocabularies hold the word its
          # designation states its kind by
          def structure_rows_of(table, group, period, page)
            party = nil
            table.xpath(".//tr[td]").each do |tr|
              party = structure_row_of(tr, party, group, period, page)
            end
          end

          # One row of a structure table, which states a working party, a
          # question under the working party the rows before it state, or
          # another group the vocabularies hold a kind for, under the units the
          # page states it under. A row whose word no vocabulary holds is set
          # aside — the heading of a section of the table names no unit — and
          # the working party stands
          def structure_row_of(row_node, party, group, period, page)
            cells = row_node.xpath("./td")
            acronym = text_of(cells.first)
            return party if acronym.empty?

            kind = structure_kind_of(acronym)
            return party unless kind

            row = structure_row_unit_of(acronym, kind, party, group, page)
            name(row, title_in(cells.last), period, page)
            state(row, ACTIVE, period, page)
            kind == WORKING_PARTY_LETTERS ? acronym : party
          end

          # The row of the unit a structure table states in one of its rows,
          # keyed from its designation as the working parties and the questions
          # are. A question sits under the working party the rows before it
          # state, and under the study group the page's own address states
          # where no row before it states one
          def structure_row_unit_of(acronym, kind, party, group, page)
            row = row_of(slug_of(acronym), kind, page)
            designate(row, acronym, page, key: kind)
            under = kind == QUESTION_LETTERS ? slug_of(party) : group
            under = slug_of(group_parameter_of(page)) if under.to_s.empty?
            structure_parents_of(row, acronym, kind, under, page)
            row
          end

          # The parents of a unit a structure table states: the unit the row
          # sits under — the working party for a question, the study group for
          # every other unit — or, where the designation names them, the study
          # groups a regional group or a joint coordination group is a group
          # of
          def structure_parents_of(row, acronym, kind, under, page)
            if named_parent_kind?(kind)
              named_parents_of(row, acronym, page)
            else
              parent(row, under, page)
            end
          end

          # Whether a row states a kind whose parent is the study group its
          # designation names, in the concept the kinds scheme maps its word to
          def named_parent_kind?(kind)
            NAMED_PARENT_KINDS.include?(shared_kind_of(kind))
          end

          # The study groups a designation names, and the sector where it names
          # none
          def named_parents_of(row, acronym, page)
            slugs = study_groups_in(acronym)
            return parent(row, SECTOR, page) if slugs.empty?

            slugs.each { |slug| parent(row, slug, page) }
          end

          # The study groups a designation names, in the letters a page states
          # a study group by
          def study_groups_in(acronym)
            numbers = acronym.to_s.scan(STUDY_GROUPS_IN_DESIGNATION).flatten
            numbers.uniq.map { |number| study_group_of("SG#{number}") }
          end

          # The kind of unit a row of a structure table states, in the word its
          # designation states it by, where the vocabularies hold that word; a
          # row that states none is set aside
          def structure_kind_of(acronym)
            word = structure_kind_word_of(acronym)
            return word if word && Schemes.known?(:kinds, SCHEME, word)

            @set_aside << acronym
            nil
          end

          # The word a designation states a unit's kind by: the letters the
          # designation opens with, except where it states the study group it
          # is a group of before them, as a regional group's acronym does
          # (SG15RG-AFR), which the letters its acronym closes with state. A
          # designation of more than one word is the heading of a section of
          # the table
          def structure_kind_word_of(acronym)
            head, tail = acronym.split("-", 2)
            head = head.to_s.strip
            return if head.empty? || head.match?(/[[:space:]]/)

            closing = tail && head[/[A-Za-z]+\z/]
            closing || head[/\A[A-Za-z]+/]
          end

          # The shared concept the kinds scheme maps the word a row states a
          # unit's kind by
          def shared_kind_of(kind)
            shared = Schemes.resolve(:kinds, SCHEME, kind)
            shared unless shared.is_a?(Schemes::Diagnostic)
          end

          # The title a row of a structure table states, which sits in its own
          # element beside the note a question carries
          def title_in(cell)
            cell.xpath(TITLE_SPAN).map { |span| text_of(span) }.first
          end

          # The management list of one study group: the posts it states, held
          # by
          # the people it names, for the period it states them for
          def read_managements(list)
            list.each do |page|
              doc = document_of(page)
              group, period = group_of(doc)
              next unless group

              doc.xpath(PERSON_ROWS).each do |tr|
                post_of(tr, group, period || @period, page)
              end
            end
          end

          # One post a management list states, where a vocabulary holds its
          # title;
          # a post whose title none holds is set aside, because a post is
          # recorded
          # with a role the vocabularies support or not at all
          def post_of(row_node, group, period, page)
            title = row_node.xpath(POST_SPAN).map { |span| text_of(span) }.first
            return unless title && !title.empty?
            unless Schemes.known?(:member_roles, SCHEME, title)
              return @set_aside << "#{group} #{title}"
            end

            row = row_of(group, STUDY_GROUP_KIND, page)
            row.posts << { title: title, holder: holder_of(row_node),
                           period: period,
                           source: source_of(page) }
            add_source(row, page)
          end

          # The mandate page of one study group: the name it states for the
          # study
          # group and the scope it constitutes it for, for the period it names
          def read_mandates(list)
            list.each do |page|
              doc = document_of(page)
              group, = group_of(doc)
              heading = doc.xpath(PERIOD_HEADINGS).map { |h| text_of(h) }.first
              next unless group && heading

              mandate_row_of(doc, group, heading, page)
            end
          end

          # The row of a study group a mandate page states the name and the
          # scope of, for the period the page names
          def mandate_row_of(doc, group, heading, page)
            period = period_of(doc) || @period
            row = row_of(group, STUDY_GROUP_KIND, page)
            name(row, name_in(heading), period, page)
            responsibilities_of(doc).each do |text|
              row.scopes << { text: text, period: period,
                              source: source_of(page) }
              add_source(row, page)
            end
          end

          # What a mandate page states a study group is responsible for
          def responsibilities_of(doc)
            doc.xpath(RESPONSIBILITY).map { |node| text_of(node) }
              .reject(&:empty?)
          end

          # A page that states a merger: the study groups it merged, the one it
          # formed, the body that decided it and the date and the period it
          # states. A page dates the merger it states or does not, and the
          # event
          # carries the date it states and no other
          def read_histories(list)
            list.each do |page|
              doc = document_of(page)
              stated = doc.xpath(MERGER_TEXT).map do |node|
                text_of(node)
              end.join(" ")
              [CONSOLIDATION, AGREEMENT].each do |pattern|
                match = stated.match(pattern)
                merger_of(match, doc, page) if match
              end
            end
          end

          # The merger a page states, on the records of the study groups it
          # replaced and of the study group it formed
          def merger_of(match, doc, page)
            facts = merger_facts_of(match, doc)
            facts[:merged].each do |slug|
              replaced_by_merger_of(@rows[slug], facts, page)
            end
            formed_by_merger_of(@rows[facts[:formed]], facts, page)
          end

          # What a merger states: the study groups it replaced, the one it
          # formed,
          # the body that decided it, the date it states and the period it
          # names
          def merger_facts_of(match, doc)
            merged = [match[:first], match[:second]].map do |number|
              study_group_of("SG#{number}")
            end
            { merged: merged, formed: study_group_of("SG#{match[:into]}"),
              decided_by: match[:decided],
              date: match.names.include?("date") ? match[:date] : nil,
              period: period_of(doc) }
          end

          # The record of a study group a merger replaced: the status for the
          # period the page names, and the event that names what replaced it
          def replaced_by_merger_of(row, facts, page)
            return unless row

            state(row, REPLACED, facts[:period], page)
            event(row, { type: MERGER, date: facts[:date], certainty: STATED,
                         decided_by: facts[:decided_by],
                         successors: [facts[:formed]] }, page)
          end

          # The record of the study group a merger formed, with the event that
          # names the study groups it merged
          def formed_by_merger_of(row, facts, page)
            return unless row

            event(row, { type: MERGER, date: facts[:date], certainty: STATED,
                         decided_by: facts[:decided_by],
                         predecessors: facts[:merged] }, page)
          end

          # The focus groups in operation: the acronym the page states in a
          # cell of
          # its own, the title in the row after it, the study group that
          # established each and the month it has been in operation since
          def read_focus_groups(list)
            list.each do |page|
              document_of(page).xpath(FOCUS_GROUP_CELLS).each do |cell|
                focus_group_of(cell, page)
              end
            end
          end

          # One focus group in operation: the acronym its own cell states, the
          # title and the study group that established it in the row after, and
          # the
          # month it has been in operation since
          def focus_group_of(cell, page)
            acronym = text_of(cell)
            return unless acronym.start_with?(FOCUS_GROUP_LETTERS)

            body = cell.parent.xpath(FOLLOWING_ROW).first
            return unless body

            designation = designation_of(text_of(body.xpath(TITLES).first))
            row = focus_group_row_of(acronym, designation, page)
            establisher_of(body, row, page)
            since = in_operation_since(body)
            in_operation_since_(row, since, page)
          end

          # The row of a focus group, designated and named as its page states
          # it
          def focus_group_row_of(acronym, designation, page)
            row = row_of(slug_of(acronym),
                         kind_of(designation[:words], acronym), page)
            designate(row, acronym, page)
            name(row, designation[:words], nil, page)
            row
          end

          # The month a focus group has been in operation since, where its page
          # states one
          def in_operation_since(body)
            body.xpath(EMPHASIS).map { |node| text_of(node) }
              .join(" ")[IN_OPERATION, 1]
          end

          # A focus group in operation since a month the page states: active
          # from
          # that month, and formed then
          def in_operation_since_(row, since, page)
            return unless since

            state(row, ACTIVE, nil, page, from: since)
            event(row, { type: FORMATION, date: since, certainty: STATED },
                  page)
          end

          # The focus groups that completed their activities: the acronym each
          # states, the months it was established and terminated in, and the
          # study
          # group that established it where the page states one as a link
          def read_concluded(list)
            list.each do |page|
              document_of(page).xpath(CONCLUDED_ITEMS).each do |item|
                concluded_group_of(item, page)
              end
            end
          end

          # One focus group that completed its activities: the acronym and the
          # title
          # its item states, the study group that established it where the item
          # states one as a link, and the months it was established and
          # terminated in
          def concluded_group_of(item, page)
            designation = designation_of(text_of(item.xpath(TITLES).first))
            acronym = designation[:acronym]
            return unless acronym

            row = focus_group_row_of(acronym, designation, page)
            establisher_of(item, row, page)
            dates = text_of(item).match(CONCLUDED_GROUP)
            completed_of(row, dates, page)
          end

          # The status and the events of a focus group the months an item
          # states
          def completed_of(row, dates, page)
            return unless dates

            state(row, CONCLUDED, nil, page, from: dates[:to])
            event(row, { type: FORMATION, date: dates[:from],
                         certainty: STATED }, page)
            event(row, { type: STATE_CHANGE, date: dates[:to],
                         certainty: STATED }, page)
          end

          # The groups ITU-R has disbanded: the study group each module of the
          # page
          # is named after and the groups it lists under it. A study group's
          # parent
          # is the sector, a joint task group's are the study groups its
          # notation
          # names, and every other group's is the study group of its module.
          # The
          # page dates none of them
          def read_disbanded(list)
            list.each do |page|
              document_of(page).xpath(DISBANDED_MODULES).each do |module_node|
                heading = text_of(module_node.xpath(DISBANDED_HEADINGS).first)
                items_of(module_node).each do |text|
                  disbanded_group_of(text, heading, page)
                end
              end
            end
          end

          # One group the page lists under a study group: designated and named
          # as
          # the page states it, under the study group its kind makes it a unit
          # of,
          # and concluded on a date the page states not
          def disbanded_group_of(text, heading, page)
            designation = designation_of(text)
            notation = designation[:acronym] || designation[:words]
            return unless notation

            acronym = designation[:acronym]
            row = disbanded_row_of(designation, text, page)
            name(row, designation[:title], nil, page)
            parents_of(row, row.kind, acronym, heading, page)
            concluded(row, page)
          end

          # The row of a disbanded group, designated as its item states it
          def disbanded_row_of(designation, text, page)
            acronym = designation[:acronym]
            notation = acronym || designation[:words]
            kind = kind_of(designation[:words] || text, acronym)
            slug = study_group_of(acronym) || slug_of(notation)
            row = row_of(slug, kind, page)
            designate(row, notation, page, acronym: !acronym.nil?)
            row
          end

          # The status and the event of a unit a list of disbanded groups names,
          # which the page dates not
          def concluded(row, page)
            state(row, CONCLUDED, nil, page)
            event(row, { type: STATE_CHANGE, certainty: STATED }, page)
          end

          # The parents of a disbanded group, by its kind and its notation: a
          # study group's, and of a group its module's heading names no study
          # group for, is the sector
          def parents_of(row, kind, acronym, heading, page)
            numbers = acronym.to_s.scan(/\d+/)
            if kind == JOINT_TASK_GROUP && numbers.length > 1
              numbers.each { |number| parent_of_number(row, number, page) }
            else
              parent(row, parent_heading_of(kind, heading, page), page)
            end
          end

          # The parent a disbanded group's kind and its module's heading
          # state: the sector for a study group and for a group its heading
          # names no study group for, and the study group the heading names
          # for every other group. A group the heading names no study group
          # for takes the study group the page's own address states — the
          # structure page of a study group states its questions under the
          # group the address carries, where the rows name them by their
          # question number alone
          def parent_heading_of(kind, heading, page)
            group = study_group_of(heading) ||
                    study_group_of(group_parameter_of(page))
            kind == STUDY_GROUP_KIND || group.nil? ? SECTOR : group
          end

          # The study group the address of a structure page states, "SG21" of
          # sgstructure.aspx?Group=21
          def group_parameter_of(page)
            stated = page.url.to_s[/[?&]Group=(\d+)/]
            stated && "SG#{stated[1]}"
          end

          # A study group a joint notation names, by the number it states
          def parent_of_number(row, number, page)
            parent(row, study_group_of("SG#{number}"), page)
          end

          # The study group that established a focus group, where the page
          # states
          # it as a link to the study group's own page
          def establisher_of(node, row, page)
            link = node.xpath(GROUP_LINKS).first
            number = link && link["href"].to_s[GROUP_PAGE, 2]
            parent(row, study_group_of("SG#{number}"), page) if number
          end

          # The groups related to a sector that are units of it: a related
          # group is
          # a unit where the vocabularies hold the words it states its kind by,
          # and everything else the page lists is a navigation to other pages
          def related_units_of(doc)
            doc.xpath(RELATED_LINKS).filter_map do |link|
              designation = designation_of(text_of(link))
              next unless designation[:acronym]

              designation if Schemes.known?(:kinds, SCHEME, designation[:words])
            end
          end

          # The items a disbanded module lists: the anchors of its list, and
          # the
          # first line of the paragraph it states an item in where it states
          # one
          def items_of(module_node)
            items = module_node.xpath(DISBANDED_ITEMS).map do |node|
              text_of(node)
            end
            items + module_node.xpath(DISBANDED_PARAGRAPHS).filter_map do |node|
              node.xpath("./text()").map do |text|
                text.text.strip
              end.find do |text|
                !text.empty?
              end
            end
          end

          # The row of a unit, made where the reading meets it first, with the
          # facts no page states yet empty
          def row_of(slug, kind, page)
            @rows[slug] ||= Row.new(
              slug: slug, kind: kind, designations: [], names: [], statuses: [],
              parents: [], posts: [], scopes: [], events: [], sources: []
            ).tap { |row| add_source(row, page) }
          end

          # A designation a page states: an acronym where it prints one, and a
          # name
          # where it prints none, keyed by the word the page states the kind by,
          # or by the word the reading read its kind through where it read one
          def designate(row, notation, page, acronym: true, key: nil)
            return if notation.to_s.empty?

            stated = row.designations.any? do |entry|
              entry[:notation] == notation
            end
            return if stated

            key ||= designation_key_of(notation, acronym, row.kind)
            row.designations << { notation: notation, acronym: acronym,
                                  key: key, source: source_of(page) }
            add_source(row, page)
          end

          # The word a designation states the kind of a unit by, which keys its
          # identifier scheme
          def designation_key_of(notation, acronym, kind)
            return kind unless acronym

            notation.split(/[^A-Za-z]+/).first
          end

          def name(row, text, period, page)
            return if text.to_s.empty?
            return if row.names.any? { |entry| entry[:text] == text }

            row.names << { text: text, period: period,
                           source: source_of(page) }
          end

          # A status a page states a unit holds, for the period that states it
          # and
          # over the interval a page dates it: a constituted unit for the years
          # of
          # its period, a focus group from the month it names, and a unit a
          # list
          # terminates or disbands over no interval at all, because no page
          # dates it
          def state(row, status, period, page, **options)
            certainty = options.fetch(:certainty, STATED)
            assignment = {
              status: status, period: period,
              certainty: certainty,
              valid: validity_for(certainty, period, options),
              source: source_of(page)
            }
            row.statuses << assignment unless row.statuses.include?(assignment)
          end

          # The interval a status holds for: the snapshot date for a status the
          # page states not and the register infers, and else the period or the
          # date the page states
          def validity_for(certainty, period, options)
            return { from: at } if certainty == INFERRED
            return unless options.fetch(:dated, true)

            validity_of(period, options[:from])
          end

          def parent(row, slug, page)
            return if row.parents.any? { |entry| entry[:slug] == slug }

            row.parents << { slug: slug, source: source_of(page) }
          end

          # An event a page states, once, where a page states it twice: the
          # readings are one event where everything but the page they were
          # read on agrees
          def event(row, facts, page)
            facts[:source] = source_of(page)
            stated = facts.except(:source)
            return if row.events.any? { |held| held.except(:source) == stated }

            row.events << facts
          end

          def add_source(row, page)
            source = source_of(page)
            return if row.sources.any? { |held| held.page == source.page }

            row.sources << source
          end

          # The interval an assignment holds for: the years of the period that
          # states it, the date a page states for it, or nothing where the page
          # states neither
          def validity_of(period, from)
            years = period.to_s.scan(YEARS)
            return { from: years.first, to: years.last } if years.length == 2
            return { from: from } if from

            nil
          end

          # The source of the facts a page states, with the digest of what it
          # held
          def source_of(page)
            @sources[page.url] ||= Unit::Source.new(
              feed: feed_of(page), page: page.url, at: at,
              sha256: Digest::SHA256.hexdigest(page.content)
            )
          end

          # The name of a page's feed: the list the lists application keys by
          # its
          # own query, and the class of page ITU publishes by its path
          def feed_of(page)
            url = page.url.to_s
            if url.include?("/lists/")
              return "itu-list-#{url[%r{lists/([a-z]+)\.aspx},
                                     1]}"
            end
            return "itu-t-focusgroups-concluded" if url.include?("concluded")
            return "itu-r-disbanded-groups" if url.include?("Disbanded")

            pages = %r{/(focusgroups|mandate|history|study-groups|studygroups)/}
            feed = url[pages, 1]
            feed ? "#{sector}-#{feed.delete('-')}" : "#{sector}-pages"
          end

          # The word a page states a unit's kind by: the words before the first
          # digit of its designation where the vocabularies hold them, and else
          # the
          # letters of the acronym it prints beside them
          # The word a page states a unit's kind by: the words before the first
          # digit
          # of what it prints, where the vocabularies hold them, and else the
          # letters
          # of the acronym it prints beside them. A word the vocabularies hold
          # neither way is stated as the page states it, and the record reports
          # it
          def kind_of(words, acronym)
            stated = kind_words_in(words) || words.to_s.split(/\d/, 2).first
            return stated.strip if stated && Schemes.known?(:kinds, SCHEME,
                                                            stated)

            letters = acronym.to_s.split(/[^A-Za-z]+/).first
            if Schemes.known?(:kinds, SCHEME,
                              letters)
              letters
            else
              stated.to_s.strip
            end
          end

          # The words a page states a unit's kind by, where the vocabularies
          # hold them: the longest run of its words from the first, because a
          # page states a kind before what the unit is about, as Special
          # Committee on Regulatory/Procedural Matters states Special Committee
          def kind_words_in(words)
            tokens = words.to_s.split(/\d/, 2).first.to_s.split
            (1..tokens.length).filter_map do |count|
              candidate = tokens.first(count).join(" ")
              candidate if Schemes.known?(:kinds, SCHEME, candidate)
            end.last
          end

          # A designation as a page states it: the acronym it prints in
          # parentheses, the words it prints before them, and the title it
          # prints
          # after the dash. A designation it prints with no acronym is its own
          # acronym, as the acronym a study groups page prints for a study
          # group is
          def designation_of(text)
            clean = text.delete(EDITORIAL_MARK).strip
            stated, title = clean.split(SEPARATOR, 2)
            head = stated.to_s.strip
            acronym = acronym_in(head)
            words = (acronym ? head[0...(head.rindex("("))] : head).strip
            { acronym: acronym || words, words: acronym ? words : nil,
              title: title&.strip }
          end

          # The acronym a designation states, which is the last group it prints
          # in
          # parentheses, because a title states words in parentheses too
          def acronym_in(head)
            head.to_s.scan(ACRONYM).flatten.last&.strip
          end

          # The name a mandate page states for a study group: what its heading
          # states after the acronym, and before the period it names
          def name_in(heading)
            heading.split(":", 2)[1].to_s.split(" (Study Period",
                                                2).first.to_s.strip
          end

          # The study group a page states a unit is under, and the period it
          # states: the link its breadcrumb makes to the study group's page,
          # and
          # where it makes none, the acronym its own heading states
          def group_of(doc)
            link = doc.xpath(GROUP_LINKS).find do |candidate|
              candidate["href"].to_s.match?(GROUP_PAGE)
            end
            return group_in(link) if link

            [study_group_of(acronym_in_heading(doc)), nil]
          end

          # The study group and the period a link to a study group's page states
          def group_in(link)
            href = link["href"]
            [study_group_of("SG#{href[GROUP_PAGE, 2]}"), href[GROUP_PAGE, 1]]
          end

          # The acronym a page's own heading states, where it makes no link to a
          # study group's page
          def acronym_in_heading(doc)
            doc.xpath(PAGE_HEADINGS).filter_map do |heading|
              designation_of(text_of(heading))[:acronym]
            end.first
          end

          # The person a management list names as holding a post: the given
          # name
          # and the family name the page prints, in its own spelling
          def holder_of(row)
            names = row.xpath(PERSON_NAMES).map do |span|
              text_of(span)
            end.reject(&:empty?)
            Unit::Agent.new(name: names.join(" "))
          end

          # The slug of the study group an acronym states, from its number as
          # an
          # integer, because a page writes the same number as 15 in an acronym
          # and
          # as 15 in a path
          def study_group_of(acronym)
            number = acronym.to_s.match(STUDY_GROUP_NUMBER)
            if number
              format(STUDY_GROUP, number: (number[1] || number[2]).to_i)
            end
          end

          def slug_of(notation)
            notation.to_s.delete(EDITORIAL_MARK).downcase
              .gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
          end

          # The root of a page, which every selector is read from: a relative
          # selector read from the document itself finds nothing, and the same
          # selector read from its root finds what a page states
          def document_of(page)
            Moxml.new.parse_html(page.content).root
          end

          # The period a page states, in the years of the first element that
          # names
          # a study period
          def period_of(doc)
            periods_of(doc).first
          end

          # The study periods a page states, in the order it states them: the
          # period it constitutes before the ones before it
          def periods_of(doc)
            doc.xpath(PERIOD_STATEMENTS).filter_map do |node|
              years = text_of(node).scan(YEARS)
              years.join("-") if years.length == 2 && years.first < years.last
            end
          end

          # The first year of a period a page states
          def year_of(period)
            period.to_s[YEARS]
          end

          # The text of a node as the page states it, with the whitespace run
          # together and the editorial mark dropped
          def text_of(node)
            node.text.delete(EDITORIAL_MARK).gsub(/[[:space:]]+/, " ").strip
          end
        end
      end
    end
  end
end
