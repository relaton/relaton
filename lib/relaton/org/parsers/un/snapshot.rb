# frozen_string_literal: true

require "digest"
require "moxml"
require "uri"

module Relaton
  module Org
    module Parsers
      class Un
        # One reading of the pages a run fetched: what each page stated about
        # the organs and the committees of the United Nations and of UNECE,
        # gathered by unit, and the digest of what the reading held, which
        # identifies it wherever a record cites it.
        #
        # A page states a unit in its own words and the reading keeps them:
        # the name as the page prints it, the designation as the page prints it
        # in parentheses or as the UN's own designations give it, the
        # establishing resolution as the page states it and the document the
        # page links. What no page states, the record states not: no date where
        # a page states none, no parent where a page states none, and no
        # officer where a page names one.
        class Snapshot
          # One unit as the pages state it: its designation and its scheme, its
          # name, the kind word its name or its page states it by, its
          # parents, its status, its events, its charter and the pages each
          # was read from
          Row = Struct.new(:slug, :kind, :designation, :scheme, :canonical,
                           :name, :abbreviations, :parents, :status, :events,
                           :charter, :sources, keyword_init: true)

          # The pages a reading reads, by the class of page, and the name of
          # each as a source states it
          FEEDS = {
            main_bodies: "un-main-bodies",
            ga_boards: "un-ga-boards",
            ga_commissions: "un-ga-commissions",
            ga_committees: "un-ga-committees",
            ga_councils: "un-ga-councils",
            ga_other: "un-ga-other",
            unece_governing_bodies: "unece-governing-bodies",
            unece_itc_terms_of_reference: "unece-itc-terms-of-reference",
            unece_cefact_introduction: "unece-cefact-introduction",
            unece_cefact_bureau: "unece-cefact-bureau",
            unece_cefact_plenary: "unece-cefact-plenary",
            unece_cefact_terms_of_reference: "unece-cefact-terms-of-reference",
          }.freeze

          # The word the main bodies page states the six principal organs by,
          # and the headings the page states each of them under
          MAIN_STATEMENT = "The main bodies of the United Nations"
          ORGAN_HEADING = ".//h2"
          CHARTER_LINK = ".//a"
          FOUNDED = /founded in (?<year>\d{4})/

          # The designations the UN gives the principal organs, which the
          # parser states beside the names the page prints. The page states
          # the Secretariat by no short designation and the record carries
          # none
          ORGAN_DESIGNATIONS = Un::ORGAN_DESIGNATIONS
          SECRETARIAT = "Secretariat"

          # The heading a General Assembly category page states over the
          # organs it lists, and the headings and the items the page states
          # under it
          GA_CATEGORY = "Subsidiary organs of the General Assembly"
          GA_REGION = "./h3 | ./h4 | ./h2 | ./ul/li"

          # The bracket an item states the resolution that established it in,
          # and the words it states a change of designation, a transformation
          # and an appointment by. An item the page appoints at the beginning
          # of each session states no resolution and no event
          ESTABLISHED = /\Aestablished by (?<decision>.+)\z/m
          RENAMED = /decided to change the designation/
          TRANSFORMED = /decided to transform/
          APPOINTED = /\Aappointed at the beginning/
          ABOLISHED =
            /abolished as of (?<day>\d+) (?<month>[A-Z][a-z]+) (?<year>\d{4})/

          # The months a note dates an abolition by, as the page writes them
          MONTHS = {
            "January" => "01", "February" => "02", "March" => "03",
            "April" => "04", "May" => "05", "June" => "06", "July" => "07",
            "August" => "08", "September" => "09", "October" => "10",
            "November" => "11", "December" => "12"
          }.freeze

          # The tribunal a note names as the one it replaced
          PREDECESSOR = "UN Administrative Tribunal"

          # The paragraph a governing bodies page states a body's name in: the
          # whole paragraph is bold, and it closes with neither the colon an
          # office label closes with nor the full stop a sentence closes with
          BOLD_PARAGRAPH = ".//p[.//b]"
          GOVERNING_HEADING = "Governing Bodies"

          # The words a paragraph states an office by, which name no body
          OFFICE_LABEL =
            /\b(?:Chairperson|Rapporteur|Convener)|
             \b(?:Members?|Kingmaker|Observers?)\b/x

          # The categories the governing bodies page states over the bodies it
          # lists. The page states the Commission and its Executive Committee
          # in one heading, which the reading reads as the two bodies it
          # names, and the page states the committees a kind of body over,
          # which the reading reads as their kind where their names state a
          # committee
          SECTORAL = "Sectoral Committees"
          OTHER_BODIES = "Other Bodies"
          COMMISSION_HEADING =
            "United Nations Economic Commission for Europe and " \
            "Executive Committee"
          COMMISSION_NAME = "United Nations Economic Commission for Europe"
          EXECUTIVE_COMMITTEE_NAME = "Executive Committee"

          # The row of the terms-of-reference table a body is stated in, the
          # cell the row states its name in, and the designations a row states
          # in parentheses: the symbol of the body the row names, and the
          # symbols of the bodies the row states it includes
          TERMS_OF_REFERENCE_ROW = ".//tbody/tr"
          NAME_CELL = "./td[1]"
          DESIGNATION =
            /\((?<notation>ECE\/TRANS\/[A-Z0-9_.\/]+|GR[A-Z]{1,4}|AETR|ITC)\)/

          # The designation the table states the committee itself by, and the
          # register slug the bodies the table states stand under where the
          # row states no body of its own above them
          ITC_DESIGNATION = "ITC"
          ITC_SLUG = "inland-transport-committee"

          # The word a designation states a kind of unit by, where the words
          # of a name state none: the World Forum states the working party it
          # is by the letters its symbol carries
          WORKING_PARTY_LETTERS = /WP\.\d+\z/
          WORKING_PARTY = "Working Party"

          # The words a name states a kind of unit by, in the order the
          # reading matches them: a specific kind of unit before the general
          # word it contains, as a working party before the committee its name
          # states, and a joint meeting before the committee of experts its
          # name states
          KIND_WORDS = [
            "Joint Meeting",
            "Ad Hoc Working Group",
            "Open-ended Working Group",
            "Working Party",
            "Working Group",
            "Ad Hoc Committee",
            "Special Committee",
            "Steering Committee",
            "Executive Committee",
            "Advisory Committee",
            "Advisory Board",
            "Advisory Group",
            "Governing Council",
            "Executive Board",
            "Group of Experts",
            "Specialized Section",
            "Team of Specialists",
            "General Assembly",
            "Plenary",
            "Commission",
            "Committee",
            "Council",
            "Assembly",
            "Board",
            "Bureau",
            "Panel",
            "Tribunal",
            "Court",
            "Secretariat",
            "Unit",
            "Process",
          ].freeze

          # The connectives a row states before the designation of a body it
          # includes, which are the page's words for what the row includes and
          # not part of the body's name
          INCLUDING =
            /\A(?:,?\s*including(?:\s+its\s+subsidiary\s+bodies)?:?|\s*and)\s*/

          # The sentence the Centre's introduction states its parentage by
          SUBSIDIARY_BODY =
            /as a subsidiary, intergovernmental body of the (?<parent>[^,.]+)/

          # The terms of reference the Centre's page states it works under,
          # the symbol it states them by, and the page it links them from
          TERMS_OF_REFERENCE = "Consolidated UN/CEFACT mandate and terms of " \
                               "reference"
          TERMS_SYMBOL = "ECE/TRADE/C/CEFACT/2017/15"

          # The Plenary and the Bureau the Centre's pages state
          PLENARY = "UN/CEFACT Plenary"
          BUREAU = "UN/CEFACT Bureau"

          attr_reader :at, :sha256

          #
          # @param sources [Hash{Symbol => Array<Relaton::Org::Parsers::Un::Page>}]
          #   the pages by the class of page
          # @param at [String] when the pages were fetched
          def initialize(sources, at:)
            @at = at
            @rows = {}
            @sources = {}.compare_by_identity
            @pages = sources.to_h { |key, pages| [key, Array(pages).compact] }
            @sha256 = Digest::SHA256.hexdigest(reading_of(sources))
            read_main_bodies
            read_ga_subsidiary_organs
            read_governing_bodies
            read_itc_terms_of_reference
            read_cefact
          end

          # What the reading held, as the pages state it
          def reading_of(sources)
            sources.values.flatten.compact.map(&:content).join
          end

          #
          # The units the reading states, in the order the pages stated them
          #
          # @return [Array<Relaton::Org::Parsers::Un::Snapshot::Row>]
          def rows
            @rows.values
          end

          #
          # The reading itself as the source of a fact no page states, which
          # the digest of what it held identifies
          #
          # @return [Relaton::Org::Unit::Source]
          def reading_source
            Unit::Source.new(feed: "un-pages", at: at, sha256: sha256)
          end

          private

          # The six principal organs the main bodies page states: the sentence
          # names them and states the Charter they were established under and
          # the year the Organization was founded in, and the headings of the
          # page state each organ under
          def read_main_bodies
            page = @pages[:main_bodies].first || return
            @feed = :main_bodies
            statement = statement_of(document_of(page))
            return unless statement

            charter = charter_of(statement, page)
            organs_of(document_of(page), charter,
                      text_of(statement)[FOUNDED, :year], page)
          end

          # The paragraph the main bodies page states the principal organs in
          def statement_of(doc)
            doc.xpath(".//p").find do |node|
              text_of(node).include?(MAIN_STATEMENT)
            end
          end

          # The organs the main bodies page states, each under the heading
          # the page states it under
          def organs_of(doc, charter, year, page)
            doc.xpath(ORGAN_HEADING).each do |heading|
              name = text_of(heading)
              designation = ORGAN_DESIGNATIONS[name]
              next unless designation || name == SECRETARIAT

              organ_of(name, designation, charter, year, page)
            end
          end

          # One principal organ, designated where the UN states a designation
          # for it
          def organ_of(name, designation, charter, year, page)
            row = row_of(slug_of(designation || name), kind_word_of(name),
                         page)
            state_name(row, name, page)
            designate(row, designation, "un-body-code", page) if designation
            form(row, date: year, decision: charter, page: page)
          end

          # The Charter the main bodies page states the organs were
          # established under: the document its link names
          def charter_of(statement, page)
            link = statement.xpath(CHARTER_LINK).first
            return unless link

            { ref: resolve(link["href"], page), identifier: text_of(link) }
          end

          # The subsidiary organs of the General Assembly the five category
          # pages state: each item states the organ, the resolution that
          # established it where it states one, and the page states each
          # category by the word it states a kind of organ by
          def read_ga_subsidiary_organs
            %i[ga_boards ga_commissions ga_committees ga_councils ga_other]
              .each { |key| read_ga_category(key) }
          end

          # One category page: the items it states under the headings it
          # states
          def read_ga_category(key)
            page = @pages[key].first || return
            @feed = key
            doc = document_of(page)
            top = doc.xpath(".//h2").find do |node|
              text_of(node).include?(GA_CATEGORY)
            end
            return unless top

            read_ga_items(top.parent, page)
          end

          # The items a category page states, in the order it states them,
          # under the headings it states them by, until the page turns to the
          # pages about the Assembly itself
          def read_ga_items(container, page)
            category = nil
            container.xpath(GA_REGION).each do |node|
              break if ga_heading_of(node) == :stop

              category = ga_region_of(node, category, page)
            end
          end

          # Whether a node of a category page turns the page to the pages
          # about the Assembly itself
          def ga_heading_of(node)
            :stop if node.name == "h2" &&
              !text_of(node).include?(GA_CATEGORY)
          end

          # What a node of a category page states: the category a heading
          # states, or the organ an item states
          def ga_region_of(node, category, page)
            return text_of(node) if ["h3", "h4"].include?(node.name)
            return category if node.name == "h2"

            ga_item_of(node, category, page)
          end

          # One item of a category page: the organ its first words name, the
          # bracket that states what established it, and the note it carries
          def ga_item_of(item, category, page)
            text = text_of(item)
            name = text.split("[", 2).first.to_s.strip
            return category if name.empty?

            row = row_of(slug_of(name), kind_word_of(name, category), page)
            state_name(row, name, page)
            state(row, page)
            parent(row, "ga", page)
            ga_event_of(row, text, item, page)
            category
          end

          # The events an item states, by the bracket it states them in and
          # the note it carries
          def ga_event_of(row, text, item, page)
            event_of(row, text[/\[(.+?)\]/m, 1], text[/\](.+)/m, 1].to_s,
                     item, page)
          end

          # The event an item states: the resolution the bracket names where
          # it states an establishment, a change of designation, a
          # transformation or an appointment, and the predecessor the note
          # names where it states the tribunal the organ replaced
          def event_of(row, bracket, note, item, page)
            return unless bracket

            case bracket
            when ESTABLISHED then established_of(row, bracket, item, page)
            when APPOINTED then nil
            else changed_of(row, bracket, item, page)
            end
            abolished_of(row, note, item, page)
          end

          # The establishment an item's bracket states
          def established_of(row, bracket, item, page)
            decision = ESTABLISHED.match(bracket)[:decision]
            form(row, date: nil,
                      decision: document_of_decision(decision, item, page),
                      page: page)
          end

          # The document an item states a decision in, by the words it states
          # it by and the link it prints for it
          def document_of_decision(identifier, item, page)
            link = item.xpath(".//a").find do |candidate|
              candidate["href"].to_s.include?("undocs.org")
            end
            Unit::DocumentRef.new(
              ref: link && resolve(link["href"], page),
              identifier: identifier.strip,
            )
          end

          # The event an item's bracket states where it states a change the
          # Assembly decided: the renaming of a designation or the
          # transformation of one organ to another
          def changed_of(row, bracket, item, page)
            type = RENAMED.match?(bracket) ? "renaming" : nil
            type ||= TRANSFORMED.match?(bracket) ? "replaced" : nil
            return unless type

            event(row, type: type, certainty: STATED,
                       decision: document_of_links(item, page))
          end

          # The document an item links, by the resolution it states
          def document_of_links(item, page, note: false)
            link = undocs_link_of(item, note: note)
            Unit::DocumentRef.new(
              ref: link && resolve(link["href"], page),
              identifier: link && text_of(link),
            )
          end

          # The resolution an item states, as the page prints its link for it
          def undocs_link_of(item, note: false)
            links = item.xpath(".//a").select do |candidate|
              candidate["href"].to_s.include?("undocs.org")
            end
            note ? links.last : links.first
          end

          # The event an item's note states: the tribunal it replaced, on the
          # date the note states
          def abolished_of(row, note, item, page)
            match = note&.match(ABOLISHED)
            return unless match

            event(row, type: "replaced", date: date_of(match),
                       certainty: STATED,
                       predecessors: [Unit::UnitRef.new(notation: PREDECESSOR)],
                       decision: document_of_links(item, page, note: true))
          end

          # The date a note states, as the day, the month and the year it
          # writes them
          def date_of(match)
            format("%<year>04d-%<month>02d-%<day>02d",
                   year: match[:year].to_i,
                   month: MONTHS.fetch(match[:month]).to_i,
                   day: match[:day].to_i)
          end

          # The bodies the governing bodies page of UNECE states: the
          # Commission and its Executive Committee in the heading that names
          # them both, the committees the page states under its category of
          # sectoral committees, and the bodies it states under its category
          # of other bodies
          def read_governing_bodies
            page = @pages[:unece_governing_bodies].first || return
            @feed = :unece_governing_bodies
            top = document_of(page).xpath(".//h1").find do |node|
              text_of(node).include?(GOVERNING_HEADING)
            end
            return unless top

            governing_bodies_of(document_of(page), page)
          end

          # The bodies the governing bodies page states, in the order it
          # states them, under the categories it states before them
          def governing_bodies_of(doc, page)
            state = { category: nil, committee: nil }
            doc.xpath(BOLD_PARAGRAPH).each do |paragraph|
              name = bold_text_of(paragraph)
              next if name.nil?

              state = governing_body_of(name, state, page)
            end
          end

          # The text a paragraph states in bold, where the paragraph states
          # nothing else: the name of a body, the name of a category, or the
          # label of an office. A paragraph that states anything beyond its
          # bold words, that closes with the colon an office label closes
          # with, that closes with the full stop a sentence closes with, or
          # that names an office rather than a body, states no name
          def bold_text_of(paragraph)
            bold = bold_of(paragraph)
            full = text_of(paragraph)
            return nil if bold.empty? || bold != full
            return nil if bold.end_with?(":", ".")
            return nil if bold.match?(OFFICE_LABEL)

            bold
          end

          # The words a paragraph states in bold
          def bold_of(paragraph)
            paragraph.xpath(".//b").map { |node| text_of(node) }
              .join(" ").strip
          end

          # One body the governing bodies page states, under the category the
          # page states before it. The heading that names the Commission and
          # its Executive Committee states two bodies; the categories name no
          # body at all; a committee the page states under its category of
          # sectoral committees is the body the committees after it stand
          # under, and a body that states no committee is under the committee
          # the page states before it
          def governing_body_of(name, state, page)
            return governing_category_of(name, state) if name == SECTORAL
            return state.merge(category: nil, committee: nil) if
              name == OTHER_BODIES
            return governing_commission_of(state, page) if
              name == COMMISSION_HEADING

            governing_row_of(name, state, page)
            state
          end

          # The category the page states over the bodies it lists after it
          def governing_category_of(name, state)
            return state.merge(category: SECTOR_KIND, committee: nil) if
              name == SECTORAL

            state
          end

          # The two bodies the heading that names the Commission and its
          # Executive Committee states
          def governing_commission_of(state, page)
            commission_of(page)
            executive_committee_of(page)
            state
          end

          # The Commission: the body code the UN gives it and the word the
          # kinds scheme holds the regional commission under
          def commission_of(page)
            row = row_of("ece", ECE_KIND, page)
            state_name(row, COMMISSION_NAME, page)
            designate(row, ECE_CODE, "un-body-code", page)
            state(row, page)
          end

          # The Executive Committee the heading names beside the Commission
          def executive_committee_of(page)
            row = row_of(slug_of(EXECUTIVE_COMMITTEE_NAME),
                         kind_word_of(EXECUTIVE_COMMITTEE_NAME), page)
            state_name(row, EXECUTIVE_COMMITTEE_NAME, page)
            state(row, page)
            parent(row, "ece", page)
          end

          # One body the governing bodies page states, of the kind its
          # category states where its name states a committee the page states
          # a sectoral committee over, and of the kind its name states where
          # it states one the category does not. A body the page states a
          # specialized section for states the code the page gives it, and a
          # body that is no committee stands under the committee the page
          # states before it
          def governing_row_of(name, state, page)
            row = row_of(governing_slug_of(name), governing_kind_of(name,
                                                                    state),
                         page)
            state_name(row, name, page)
            governing_designate_of(row, name, page)
            state(row, page)
            governing_parent_of(row, name, state, page)
            row
          end

          # The register slug of a body the governing bodies page states: the
          # code the page gives a specialized section, the Centre's own, and
          # the name of every other body
          def governing_slug_of(name)
            code = name[SECTION_CODES, 1]
            return slug_of(code) if code
            return "cefact" if name.include?(CEFACT_CODE)

            slug_of(name)
          end

          # The kind of a body the governing bodies page states, by the word
          # its category states over the committees of the Commission, and by
          # the word its name states
          def governing_kind_of(name, state)
            if state[:category] == SECTOR_KIND &&
                name.match?(/\bCommittee\b/)
              return state[:category]
            end

            kind_word_of(name, state[:category])
          end

          # The designation of a body the governing bodies page states, where
          # the page gives it one
          def governing_designate_of(row, name, page)
            code = name[SECTION_CODES, 1]
            if code
              designate(row, code, "un-symbol-organ", page)
            elsif name.include?(CEFACT_CODE)
              cefact_of(row, page)
            end
          end

          # The body a governing bodies page states a body under: the
          # Commission for a committee the page states a sectoral committee
          # over, and the committee the page states before it for a body that
          # states no committee
          def governing_parent_of(row, name, state, page)
            if state[:category] == SECTOR_KIND &&
                name.match?(/\bCommittee\b|\bConference\b/)
              parent(row, "ece", page)
              state[:committee] = row
            else
              under = state[:committee]&.slug || "ece"
              parent(row, under, page)
            end
          end

          # The Centre: the designation the UN gives it and the word the kinds
          # scheme holds the register's own row for it under
          def cefact_of(row, page)
            designate(row, CEFACT_CODE, "un-body-code", page)
            row.kind = CEFACT_KIND
          end

          # The subsidiary bodies of the Inland Transport Committee its
          # terms-of-reference page states, each with the symbol the page
          # states it by. A row of the table states one body, and the bodies
          # the row states it includes; each of those is a body under the one
          # the row names before it
          def read_itc_terms_of_reference
            page = @pages[:unece_itc_terms_of_reference].first || return
            @feed = :unece_itc_terms_of_reference
            document_of(page).xpath(TERMS_OF_REFERENCE_ROW).each do |tr|
              text = text_of(tr.xpath(NAME_CELL).first)
              itc_row_of(text, page) unless text.empty?
            end
          end

          # One row of the terms-of-reference table: the body its first
          # designation names, under the committee or the Commission, and the
          # bodies the designations after it name, each under the body before
          # it. A row that states no designation states the bureau of the
          # committee
          def itc_row_of(text, page)
            matches = designations_of(text)
            return bureau_of(text, page) if matches.empty?

            under = itc_under_of(matches.first[:notation])
            matches.each_with_index do |match, index|
              row = itc_unit_of(itc_name_of(text, matches, index),
                                match[:notation], under, page)
              under = row.slug if index.zero?
            end
          end

          # The designations a row of the terms-of-reference table states
          def designations_of(text)
            text.to_enum(:scan, DESIGNATION).map { Regexp.last_match }
          end

          # The body a row of the table stands under, where the row names the
          # committee itself under the Commission
          def itc_under_of(notation)
            return "ece" if notation == ITC_DESIGNATION

            symbol_parent_of(notation) || ITC_SLUG
          end

          # The words a row of the table states before the designation the
          # index names, without the words the page states what it includes by
          def itc_name_of(text, matches, index)
            from = index.zero? ? 0 : matches[index - 1].end(0)
            text[from...matches[index].begin(0)].sub(INCLUDING, "").strip
          end

          # The body a symbol states its bearer under, where the symbol
          # states a body above it: the Working Party a group of experts is
          # stated under states the symbol of the working party in its own
          def symbol_parent_of(notation)
            prefix = notation[/\AECE\/TRANS\/(SC\.\d+|WP\.\d+)\//, 1]
            prefix && slug_of("ECE/TRANS/#{prefix}")
          end

          # One body the terms-of-reference table states, designated by the
          # symbol the page gives it and of the kind its name states, where
          # the name states one, and of the kind its symbol states where it
          # states none
          def itc_unit_of(name, notation, under, page)
            slug = notation == ITC_DESIGNATION ? ITC_SLUG : slug_of(notation)
            row = row_of(slug,
                         kind_word_of(name) || letters_kind_of(notation),
                         page)
            state_name(row, name, page)
            designate(row, notation, itc_scheme_of(notation), page)
            state(row, page)
            parent(row, under, page) if under
            row
          end

          # The scheme the identifier_schemes scheme gives a symbol of the
          # table: the organ-symbol scheme for the symbols of the bodies the
          # UN numbers, and the body-code scheme for the Committee's own
          def itc_scheme_of(notation)
            if notation.start_with?("ECE/TRANS/", "GR") ||
                notation == "AETR"
              "un-symbol-organ"
            else
              "un-body-code"
            end
          end

          # The bureau of the committee, which the table states without a
          # symbol
          def bureau_of(text, page)
            return unless text.include?("Bureau")

            row = row_of(slug_of(text), kind_word_of(text), page)
            state_name(row, text, page)
            state(row, page)
            parent(row, ITC_SLUG, page)
          end

          # The Centre and its Plenary and Bureau: the parentage its
          # introduction states, the bodies its pages state, and the terms of
          # reference its page states it works under
          def read_cefact
            read_cefact_introduction
            read_cefact_body(:unece_cefact_bureau, BUREAU)
            read_cefact_body(:unece_cefact_plenary, PLENARY)
            read_cefact_terms_of_reference
          end

          # The parentage the Centre's introduction states: a subsidiary,
          # intergovernmental body of the committee of UNECE the page names
          def read_cefact_introduction
            page = @pages[:unece_cefact_introduction].first || return
            @feed = :unece_cefact_introduction
            stated = parentage_statement_of(document_of(page))
            return unless stated

            row = row_of("cefact", nil, page)
            row.parents << { organization: Unit::Agent.new(name: stated),
                             source: source_of(page) }
            add_source(row, page)
          end

          # The committee the Centre's introduction states it is a subsidiary
          # intergovernmental body of
          def parentage_statement_of(doc)
            doc.xpath(".//p").map { |node| text_of(node) }
              .join(" ")[SUBSIDIARY_BODY, :parent]
          end

          # One of the bodies of the Centre its pages state: the Plenary or
          # the Bureau, each under the Centre
          def read_cefact_body(key, name)
            page = @pages[key].first || return
            @feed = key
            doc = document_of(page)
            return unless doc.xpath(".//h1 | .//p").any? do |node|
              text_of(node).include?(name)
            end

            row = row_of(slug_of(name), kind_word_of(name), page)
            state_name(row, name, page)
            state(row, page)
            parent(row, "cefact", page)
          end

          # The terms of reference the Centre's page states it works under,
          # with the document the page states them in
          def read_cefact_terms_of_reference
            page = @pages[:unece_cefact_terms_of_reference].first || return
            @feed = :unece_cefact_terms_of_reference
            row_node = document_of(page).xpath(".//tr").find do |tr|
              text_of(tr).include?(TERMS_OF_REFERENCE)
            end
            return unless row_node

            charter_of_terms_of_reference(row_node, page)
          end

          # The charter the terms-of-reference row states the Centre works
          # under: the document the row names and the page it links
          def charter_of_terms_of_reference(row_node, page)
            return unless text_of(row_node).include?(TERMS_SYMBOL)

            link = row_node.xpath(".//a").first
            return unless link

            charter_of_cefact(link, page)
          end

          # The charter of the Centre, from the page the terms-of-reference
          # row links
          def charter_of_cefact(link, page)
            row = row_of("cefact", nil, page)
            row.charter = {
              document: Unit::DocumentRef.new(
                ref: resolve(link["href"], page), identifier: TERMS_SYMBOL,
              ),
              source: source_of(page),
            }
            add_source(row, page)
          end

          # The row of a unit, made where the reading meets it first, with the
          # facts no page states yet empty
          def row_of(slug, kind, page)
            @rows[slug] ||= Row.new(
              slug: slug, kind: kind, designation: nil, scheme: nil,
              canonical: false, name: nil, abbreviations: [], parents: [],
              status: [], events: [], charter: nil, sources: []
            ).tap { |row| add_source(row, page) }
          end

          # The name a page states a unit by, kept as the page writes it
          def state_name(row, name, page)
            return if row.name == name

            row.name = name
            add_source(row, page)
          end

          # A designation a page or the UN states a unit by, with the scheme
          # the identifier_schemes scheme gives it
          def designate(row, notation, scheme, page)
            return if notation.nil? || row.designation == notation

            row.designation = notation
            row.scheme = scheme
            row.canonical = true
            add_source(row, page)
          end

          # The status the pages state every organ and committee they list
          # under: active, as the page states it
          def state(row, page)
            return if row.status.any?

            row.status << { status: ACTIVE, source: source_of(page) }
          end

          # A parent the page states a unit under: the register URI of the
          # unit the reading states, or the organization the page names where
          # it names no unit of the reading
          def parent(row, slug, page)
            return if slug.nil?
            return if row.parents.any? { |entry| entry[:slug] == slug }

            row.parents << { slug: slug, source: source_of(page) }
          end

          # The formation of a unit: the date and the document the page
          # states, where it states either
          def form(row, date:, decision:, page:)
            event(row, type: FORMATION, date: date, certainty: STATED,
                       decision: decision && Unit::DocumentRef.new(**decision))
            add_source(row, page)
          end

          # An event a page states, once, where a page states it twice: the
          # readings are one event where everything but the page they were
          # read on agrees
          def event(row, type:, certainty:, **rest)
            facts = { type: type, certainty: certainty, **rest }
            return if row.events.include?(facts)

            row.events << facts
          end

          def add_source(row, page)
            source = source_of(page)
            return if row.sources.any? { |held| held.page == source.page }

            row.sources << source
          end

          # The source of the facts a page states, with the digest of what it
          # held
          def source_of(page)
            @sources[page] ||= Unit::Source.new(
              feed: FEEDS.fetch(@feed, "un-pages"), page: page.url, at: at,
              sha256: Digest::SHA256.hexdigest(page.content)
            )
          end

          # The word a page or a name states a kind of unit by: the first of
          # the kinds words the name states, and where it states none, the
          # word a category states over the unit
          def kind_word_of(name, category = nil)
            KIND_WORDS.find do |candidate|
              name.match?(/\b#{Regexp.escape(candidate)}\b/i)
            end || category
          end

          # The word a designation states a kind of unit by, where a name
          # states none: the World Forum's symbol states the working party it
          # is by its letters
          def letters_kind_of(notation)
            WORKING_PARTY_LETTERS.match?(notation) ? WORKING_PARTY : nil
          end

          def slug_of(text)
            text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
          end

          # The root of a page, which every selector is read from: a relative
          # selector read from the document itself finds nothing, and the same
          # selector read from its root finds what a page states
          def document_of(page)
            Moxml.new.parse_html(page.content).root
          end

          # The address a page states a document at, as the page's own address
          # resolves it
          def resolve(href, page)
            URI.join(page.url, href).to_s
          end

          # The text of a node as the page states it, with the whitespace run
          # together and the space a page writes that does not break dropped
          def text_of(node)
            node.text.gsub(/[[:space:]\u00A0]+/, " ").strip
          end
        end
      end
    end
  end
end
