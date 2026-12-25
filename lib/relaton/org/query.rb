# frozen_string_literal: true

require "date"
require_relative "../context"

module Relaton
  module Org
    # The query surface over an index of unit records (relaton/relaton#679):
    # every method answers records and counts, never strings, so the API layer
    # of an application mounts it. A unit is named by any identifier any of its
    # records states it by, or by a register URI; where several registers hold
    # one unit, every answer states the records the unit has and the one whose
    # register mints the identifier the others refer to.
    #
    #   query = Relaton::Org::Query.new(Relaton::Org::Index.load("register"))
    #   query.search(sdo: "ISO", kind: "technical-bodies", q: "screw threads")
    #   query.at("ISO/TC 1", "2019-06-01").status.certainty
    #   # => "stated", or "inferred"
    class Query
      # The answer to a list or a search: the records that match, the counts
      # over them, and the status assignment each matched record is answered
      # by, so whether the assignment is stated or inferred is never hidden.
      Result = Struct.new(:records, :assignments, :facets,
                          keyword_init: true) do
        def total
          records.length
        end
      end

      # One unit as it was at a date: the status assignment in force, the
      # identifiers, names, abbreviations, memberships and posts whose
      # validity covers the date, and the record whose register mints the
      # unit's identifier.
      State = Struct.new(:record, :date, :status, :identifiers, :names,
                         :abbreviations, :membership, :posts,
                         keyword_init: true)

      # One record as a query reads it: the record, the status assignment the
      # answer is about (the last one, or the one in force at the date the
      # query states), the query and the filters of the query.
      Match = Struct.new(:record, :status, :query, :filters)

      # The names of the filters of the surface, one entry each: a new filter
      # is one name here and one predicate in {.filters}, never a branch in the
      # search. status_at is the date the status and the certainty of an answer
      # are read at, and requires an assignment in force at it;
      # with_descendants widens parent and is no filter of its own.
      FILTERS = %i[
        sdo register kind status status_at certainty parent member
        secretariat duration period q
      ].freeze

      # The predicates those names stand for. Each is a Proc, so the table is
      # Context, not a global constant: a Proc is never shareable (its `self`
      # is not), and a non-main Ractor reading a constant of them raises
      # `Ractor::IsolationError` (docs/ractor.md). Every Ractor builds its own
      # on first use; {.reset_filters!} drops this Ractor's.
      #
      # @return [Hash{Symbol => Proc}]
      def self.filters
        Relaton::Context.current.fetch(:org_query_filters) do
          {
            sdo: ->(match, value) { Matching.agent?(match.record.sdo, value) },
            register: ->(match, value) { Matching.register?(match.record, value) },
            kind: ->(match, value) { Matching.kind?(match.record, value) },
            status: ->(match, value) { match.status&.status == value },
            status_at: ->(match, _value) { !match.status.nil? },
            certainty: ->(match, value) { match.status&.certainty == value },
            parent: ->(match, value) do
              match.query.under?(match.record, value,
                                match.filters[:with_descendants])
            end,
            member: ->(match, value) do
              match.record.members.any? do |membership|
                Matching.agent?(membership.member, value)
              end
            end,
            secretariat: ->(match, value) do
              match.record.secretariats.any? do |secretariat|
                Matching.agent?(secretariat.organization, value)
              end
            end,
            duration: ->(match, value) { Matching.duration?(match.record, value) },
            period: ->(match, value) { Matching.period?(match.record, value) },
            q: ->(match, value) { Matching.text?(match.record, value) },
          }.freeze
        end
      end

      # Drop this Ractor's filter table (the spec seam).
      def self.reset_filters!
        Relaton::Context.current.reset(:org_query_filters)
      end

      MODIFIERS = %i[with_descendants].freeze

      attr_reader :index

      # @param index [Relaton::Org::Index]
      def initialize(index)
        @index = index
      end

      #
      # The records that match the filters, with the counts over them; the
      # entry of the surface that lists, where search is the entry that reads
      # free text
      #
      # @param filters [Hash]
      # @return [Relaton::Org::Query::Result]
      # @raise [Relaton::Org::Error] when a filter is not one of the surface,
      #   or the date of status_at states no date the record's own pattern
      #   reads
      def list(filters = {})
        search(filters)
      end

      #
      # The records that match the filters and the free text, with the counts
      # over them. The free text q reads the names of every language, the
      # abbreviations and the identifiers' notations, as a substring,
      # case-insensitively; every other filter reads its value as the records
      # state it, case-insensitively where a word is read.
      #
      # @param filters [Hash]
      # @return [Relaton::Org::Query::Result]
      def search(filters = {})
        run(filters)
      end

      #
      # The canonical record of the unit an identifier or a register URI names
      #
      # @param id [String]
      # @param scheme [String, nil] the identifier scheme, where the bare
      #   notation does not resolve on its own
      # @return [Relaton::Org::Unit, nil]
      def find(id, scheme: nil)
        @index.find(id, scheme: scheme)
      end

      #
      # Every record of the unit an identifier or a register URI names
      #
      # @param id [String]
      # @param scheme [String, nil]
      # @return [Array<Relaton::Org::Unit>]
      def records_of(id, scheme: nil)
        @index.records_of(id, scheme: scheme)
      end

      #
      # The paths of a unit, one per parent: a path is an array of the records
      # the parentage resolves to, ending at the parentage as it is stated
      # where nothing resolves to it
      #
      # @param id [String]
      # @return [Array<Array>]
      def paths(id)
        group = @index.group_of(id)
        group ? @index.paths_of(group.key) : []
      end

      #
      # The units a unit states as its parents
      #
      # @param id [String]
      # @return [Array]
      def children(id)
        keys_for(:child, id)
      end

      #
      # The units a unit is under: every unit its paths pass through, beyond
      # the unit itself
      #
      # @param id [String]
      # @return [Array]
      def ancestors(id)
        nodes = paths(id).flat_map { |path| path.drop(1) }
        nodes.uniq { |node| node_key(node) }
      end

      #
      # The units under a unit
      #
      # @param id [String]
      # @return [Array<Relaton::Org::Unit>]
      def descendants(id)
        keys_for(:descendant, id)
      end

      #
      # The units an unit's events state as its successors, and the units
      # whose events state it as their predecessor
      #
      # @param id [String]
      # @return [Array]
      def successors(id)
        group = @index.group_of(id)
        return [] unless group

        @index.successor_nodes_of(group.key).map { |node| node_of(node) }
      end

      #
      # The units an unit's events state as its predecessors, and the units
      # whose events state it as their successor
      #
      # @param id [String]
      # @return [Array]
      def predecessors(id)
        group = @index.group_of(id)
        return [] unless group

        @index.predecessor_nodes_of(group.key).map { |node| node_of(node) }
      end

      #
      # The unit as it was at a date: the status assignment in force, the last
      # stated one where several registers state one, and the identifiers,
      # names, abbreviations, memberships and posts whose validity covers the
      # date. A notation several units share is pinned to the one whose
      # stated validity covers the date; where no unit states one, the unit
      # that states no validity at all answers.
      #
      # @param id [String]
      # @param date [String] a date at the precision the records state theirs
      # @return [Relaton::Org::Query::State, nil]
      # @raise [Relaton::Org::Error] when the date states no date, or the
      #   notation names several units at the date
      def at(id, date)
        assert_date(date)
        groups = @index.groups_of(id)
        return nil if groups.empty?

        state_of(group_at_date(groups, id, date), date)
      end

      #
      # The events of a unit, of every record that states it, in the order of
      # their dates, the undated ones last
      #
      # @param id [String]
      # @return [Array<Relaton::Org::Unit::Event>]
      def events(id)
        group = @index.group_of(id)
        return [] unless group

        ordered = group.records.flat_map(&:events).each_with_index
          .sort_by { |event, position| order_of(event, position) }
        ordered.map(&:first)
      end

      #
      # Whether a record is under a unit, directly where with_descendants is
      # false and under it or one of its ancestors where it is true
      #
      # @param record [Relaton::Org::Unit]
      # @param value [String] the unit, as an identifier or a register URI
      # @param with_descendants [Boolean]
      # @return [Boolean]
      def under?(record, value, with_descendants)
        group = @index.group_of(record.id)
        target = @index.group_of(value.to_s)
        return false if group.nil? || target.nil?

        keys = if with_descendants
                 @index.ancestor_keys_of(group.key)
               else
                 @index.parent_keys_of(group.key)
               end
        keys.include?(target.key)
      end

      #
      # The duration of a unit's kind, as its record states it and as the kind
      # scheme gives the concept where the record states none
      #
      # @param record [Relaton::Org::Unit]
      # @return [String, nil]
      def duration_of(record)
        Matching.duration_of(record)
      end

      private

      def run(filters)
        assert_filters(filters)
        date = filters[:status_at]
        assert_date(date) if date
        matches = matching_records(filters, date)
        Result.new(
          records: matches.map(&:record),
          assignments: matches.to_h { |match| [match.record.id, match.status] },
          facets: facets_of(matches),
        )
      end

      def assert_filters(filters)
        unknown = filters.keys - FILTERS - MODIFIERS
        return if unknown.empty?

        raise Error,
              "no filter #{unknown.join(', ')}: the surface reads " \
              "#{FILTERS.join(', ')} (with_descendants widens parent)"
      end

      def matching_records(filters, date)
        stated = stated_filters(filters)
        @index.records.filter_map do |record|
          match = Match.new(record, assignment_in_force(record, date), self,
                            filters)
          next unless matches_filters?(match, stated)

          match
        end
      end

      def stated_filters(filters)
        filters.select { |name, value| FILTERS.include?(name) && !value.nil? }
      end

      def matches_filters?(match, stated)
        predicates = self.class.filters
        stated.all? { |name, value| predicates.fetch(name).call(match, value) }
      end

      # The assignment the answer is about: the last one the record states
      # where the query states no date, and the last one in force at the date
      # where it does. Whether the assignment is stated or inferred is read
      # from it, never guessed.
      def assignment_in_force(record, date)
        return record.status.last if date.nil?

        record.status.select do |assignment|
          Dates.cover?(assignment.valid, date)
        end.last
      end

      def state_of(group, date)
        State.new(
          record: group.canonical,
          date: date,
          status: status_at_date(group, date),
          identifiers: facts_at_date(group, date, &:identifiers),
          names: facts_at_date(group, date, &:names),
          abbreviations: facts_at_date(group, date, &:abbreviations),
          membership: facts_at_date(group, date, &:members),
          posts: facts_at_date(group, date, &:posts),
        )
      end

      # The one unit a notation shared by several names at a date: the unit
      # whose stated validity covers the date, and where none states one, the
      # unit that states no validity at all. The record a register splits a
      # designation over states what it states: ITU-R WP 6B's 2019 record
      # states no validity and its 2023 record states 2023-2027, so a date
      # before 2023 answers the former and a date in 2023-2027 the latter.
      def group_at_date(groups, id, date)
        group = designated_group(groups, date)
        return group if group

        raise Error, "#{id} names several units at #{date}: " \
                     "#{groups.map(&:key).join(', ')}"
      end

      def designated_group(groups, date)
        covering = groups.select { |group| designated_at?(group, date) }
        return covering.first if covering.length == 1

        undated = groups.select { |group| designation_validities(group).empty? }
        undated.first if covering.empty? && undated.length == 1
      end

      # Whether a unit states a validity covering the date for the designation
      # the query names it by
      def designated_at?(group, date)
        validities = designation_validities(group)
        return false if validities.empty?

        validities.any? { |valid| Dates.cover?(valid, date) }
      end

      # Every validity the records of a unit state for a fact that names it
      def designation_validities(group)
        group.records.flat_map do |record|
          record.status.map(&:valid) +
            record.names.map(&:valid) +
            record.abbreviations.map(&:valid) +
            record.identifiers.map(&:valid)
        end.compact
      end

      # The one assignment in force at a date, in date order: the assignment
      # whose validity begins latest answers, so an inferred conclusion dated
      # by the snapshot masks the earlier assignment it closes; where two
      # registers state the same date, the stated assignment answers.
      def status_at_date(group, date)
        in_force = group.records.flat_map(&:status)
          .select { |assignment| in_force?(assignment, date) }
        in_force.max_by { |assignment| assignment_order(assignment) }
      end

      def in_force?(assignment, date)
        Dates.cover?(assignment.valid, date)
      end

      # The order an assignment answers in: the day its validity begins, then
      # whether the body states it
      def assignment_order(assignment)
        from = assignment.valid&.from
        start = (from && Dates.span(from)&.first) || 0
        [start, assignment.certainty == "stated" ? 1 : 0]
      end

      def facts_at_date(group, date, &)
        facts = group.records.flat_map(&)
        facts.select { |fact| Dates.cover?(fact_validity(fact), date) }
      end

      # A post carries its validity as its term; every other dated fact of the
      # record carries it as valid
      def fact_validity(fact)
        fact.is_a?(Unit::Post) ? fact.term : fact.valid
      end

      def facets_of(matches)
        {
          "sdo" => counts(matches) { |match| facet_sdo(match.record) },
          "kind" => counts(matches) { |match| facet_kind(match.record) },
          "status" => counts(matches) do |match|
            match.status&.status || "none"
          end,
          "secretariat" => facet_secretariats(matches),
        }
      end

      def facet_sdo(record)
        return "none" unless record.sdo

        record.sdo.name || record.sdo.abbreviation || "none"
      end

      def facet_kind(record)
        return "none" unless record.kind

        record.kind.shared || record.kind.concept || "none"
      end

      def facet_secretariats(matches)
        matches.each_with_object({}) do |match, counted|
          secretariat_keys(match.record).each do |key|
            counted[key] = counted.fetch(key, 0) + 1
          end
        end
      end

      def secretariat_keys(record)
        keys = record.secretariats.map do |secretariat|
          facet_agent(secretariat.organization)
        end.uniq
        keys.empty? ? ["none"] : keys
      end

      def facet_agent(organization)
        return "none" unless organization

        organization.abbreviation || organization.name || "none"
      end

      def counts(matches)
        matches.each_with_object({}) do |match, counted|
          key = yield(match)
          counted[key] = counted.fetch(key, 0) + 1
        end
      end

      def keys_for(kind, id)
        group = @index.group_of(id)
        return [] unless group

        keys = if kind == :child
                 @index.child_keys_of(group.key)
               else
                 @index.descendant_keys_of(group.key)
               end
        keys.map { |key| @index.group_at(key).canonical }
      end

      def node_of(node)
        node.is_a?(Index::Group) ? node.canonical : node
      end

      def node_key(node)
        if node.is_a?(Unit)
          node.id
        else
          [node.ref, node.scheme, node.notation].compact.join("|")
        end
      end

      def order_of(event, position)
        [event.date ? 0 : 1, event.date.to_s, position]
      end

      def assert_date(date)
        return if Dates.span(date)

        raise Error, "#{date.inspect} states no date the records' own " \
                     "pattern reads: a year, a year and a month, a full date"
      end

      # The facts of the records the dates of the record model are read with:
      # a year, a year and a month, a full date, or a full date with a time of
      # day, at the precision the body states it at. A fact of no validity, or
      # one whose validity states no bound, holds for every date.
      module Dates
        PATTERN = /
          \A(\d{4})(?:-(\d{2}))?(?:-(\d{2}))?(?:T\d{2}:\d{2}(?::\d{2})?Z)?\z
        /x

        class << self
          #
          # The range of days a stated date covers, at the precision it states
          #
          # @param stated [String]
          # @return [Array<Integer, Integer>, nil] the first and the last day,
          #   as Julian day numbers, or nil where the date states none
          def span(stated)
            match = PATTERN.match(stated.to_s)
            return unless match

            from = day_start(match)
            [from.jd, day_end(match, from).jd]
          end

          #
          # Whether a fact's validity holds at a date
          #
          # @param valid [Relaton::Org::Unit::Validity, nil]
          # @param date [String]
          # @return [Boolean]
          def cover?(valid, date)
            return true unless valid

            point = span(date).first
            from = valid.from && span(valid.from)
            to = valid.to && span(valid.to)
            open_from?(from, point) && open_to?(to, point)
          end

          private

          def day_start(match)
            ::Date.new(match[1].to_i, match[2]&.to_i || 1, match[3]&.to_i || 1)
          end

          def day_end(match, from)
            return from if match[3]
            return ::Date.new(match[1].to_i, match[2].to_i, -1) if match[2]

            ::Date.new(match[1].to_i, 12, -1)
          end

          def open_from?(from, point)
            from.nil? || from.first <= point
          end

          def open_to?(to, point)
            to.nil? || point <= to.last
          end
        end
      end

      # The readers the filters of the surface state their values with. Each
      # reads what a record states, case-insensitively, and answers a boolean;
      # a filter of the surface adds at most one reader here.
      module Matching
        module_function

        def agent?(agent, value)
          return false unless agent

          [agent.ref, agent.name, agent.abbreviation].compact.any? do |stated|
            stated.casecmp(value.to_s).zero?
          end
        end

        # The register directory a record is held in, which is the only surface
        # that separates ITU's two sectors: sdo=ITU cannot
        def register?(record, value)
          register = record.id.to_s[%r{\Ahttps://relaton\.org/units/([^/]+)}, 1]
          register&.casecmp(value.to_s)&.zero?
        end

        def kind?(record, value)
          kind = record.kind
          return false unless kind

          kind.shared == value ||
            kind.concept.to_s.casecmp(value.to_s).zero? ||
            Schemes.kind_closure(value).include?(kind.shared)
        end

        def duration?(record, value)
          duration_of(record) == value
        end

        def duration_of(record)
          record.kind&.duration || Schemes.duration_of(record.kind&.shared)
        end

        def period?(record, value)
          periods_of(record).any? do |stated|
            stated.casecmp(value.to_s).zero?
          end
        end

        def periods_of(record)
          (record.status + record.members + record.posts + record.scope)
            .filter_map(&:period)
        end

        def text?(record, value)
          needle = value.to_s.downcase
          texts_of(record).any? { |stated| stated.downcase.include?(needle) }
        end

        # The text of a record the free text reads: the names of every
        # language, the abbreviations and the identifiers' notations
        def texts_of(record)
          record.names.filter_map(&:text) +
            record.abbreviations.filter_map(&:text) +
            record.identifiers.filter_map(&:notation)
        end
      end
    end
  end
end
