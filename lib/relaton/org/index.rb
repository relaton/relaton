# frozen_string_literal: true

require "date"
require "yaml"

module Relaton
  module Org
    # The index over a directory of unit records: every file under the
    # directory and its subdirectories read once into memory (relaton/
    # org-units-data holds one YAML file per unit), the records that resolve
    # to one unit through a canonical identifier grouped, and the maps the
    # query surface reads from them, computed from the records and cached.
    #
    # Identity is the register URI: two records are one unit only through an
    # identifier pair — scheme and notation — that is canonical in at least
    # one of the two records joined, and whose stated validity overlaps. A
    # derived or non-canonical identifier (OIML's oiml-tc and oiml-sc lookup
    # attributes) and a designation reused across periods (ITU-R WP 6B) never
    # join records. A bare notation resolves only where it is the whole
    # canonical notation or the local designation of exactly one unit; a
    # scheme-qualified lookup reaches the non-canonical identifiers.
    #
    #   index = Relaton::Org::Index.load("register")
    #   index.find("ISO/IEC JTC 1")   # the canonical record of the unit
    #   index.find("SC1", scheme: "oiml-sc")  # raises: local to every TC
    #   index.records_of("ISO/IEC JTC 1").length  # every record that states it
    class Index
      # The records of one unit: every record that states it, across registers
      # where more than one holds it, and the canonical one, whose register
      # mints the identifier the others refer to. The key is the canonical
      # record's register URI.
      Group = Struct.new(:records, :canonical, keyword_init: true) do
        def key
          canonical.id
        end
      end

      EMPTY = [].freeze

      # A date as the records state one: a year, a year and a month, a full
      # date, or a full date with a time of day
      VALIDITY_PATTERN = /
        \A(\d{4})(?:-(\d{2}))?(?:-(\d{2}))?(?:T\d{2}:\d{2}(?::\d{2})?Z)?\z
      /x

      attr_reader :dir, :records

      class << self
        # Reads every *.yaml file under the directory and its subdirectories
        # as a unit record, and builds the index over them
        #
        # @param dir [String] the directory of unit records
        # @return [Relaton::Org::Index]
        # @raise [Relaton::Org::Error] when a file does not read as a unit
        #   record: the path is named, and nothing is skipped silently
        def load(dir)
          records = Dir[File.join(dir, "**", "*.yaml")].map do |path|
            read(path)
          end
          new(records, dir: dir)
        end

        private

        def read(path)
          Unit.from_yaml(File.read(path, encoding: "UTF-8"))
        rescue StandardError => e
          raise Error, "#{path} does not read as a Relaton::Org::Unit: " \
                       "#{e.class}: #{e.message}"
        end
      end

      # @param records [Array<Relaton::Org::Unit>]
      # @param dir [String, nil] the directory the records were read from
      def initialize(records, dir: nil)
        @dir = dir
        @records = records
        @by_id = {}
        @identities = Hash.new { |hash, key| hash[key] = {} }
        file_records
        resolve_groups
        file_lookups
      end

      #
      # The unit an identifier or a register URI names, as its canonical record
      #
      # @param id [String] a register URI, or an identifier notation of the
      #   unit, in any of the schemes its records state it in
      # @param scheme [String, nil] the identifier scheme the notation is
      #   stated in, where the caller qualifies a lookup the bare notation
      #   cannot resolve on its own
      # @return [Relaton::Org::Unit, nil]
      # @raise [Relaton::Org::Error] when the notation names several units
      def find(id, scheme: nil)
        group_of(id, scheme: scheme)&.canonical
      end

      #
      # Every record of the unit an identifier or a register URI names
      #
      # @param id [String]
      # @param scheme [String, nil]
      # @return [Array<Relaton::Org::Unit>]
      def records_of(id, scheme: nil)
        group = group_of(id, scheme: scheme)
        group ? group.records : EMPTY
      end

      #
      # The unit an identifier or a register URI names
      #
      # @param id [String]
      # @param scheme [String, nil]
      # @return [Relaton::Org::Index::Group, nil]
      # @raise [Relaton::Org::Error] when the notation names several units
      def group_of(id, scheme: nil)
        group = @group_of_by_id[id]
        return group if group

        candidates = groups_of(id, scheme: scheme)
        return nil if candidates.empty?
        if candidates.length > 1
          raise Error, "#{id} names several units: " \
                       "#{describe_groups(candidates, id, scheme)}"
        end

        candidates.first
      end

      #
      # Every unit an identifier or a register URI names. A bare notation
      # names the units whose whole canonical notation or local designation
      # it is, and the units that state it as an identifier only where no
      # record states it canonically; a scheme-qualified notation names every
      # unit that states it in that scheme, which may be several while the
      # notation is local to a parent.
      #
      # @param id [String]
      # @param scheme [String, nil]
      # @return [Array<Relaton::Org::Index::Group>]
      def groups_of(id, scheme: nil)
        group = @group_of_by_id[id]
        return [group] if group

        scheme ? groups_of_scheme(scheme, id) : groups_of_notation(id)
      end

      #
      # The group a group key names, the reverse of Group#key
      #
      # @param key [String] the canonical record's register URI
      # @return [Relaton::Org::Index::Group, nil]
      def group_at(key)
        @group_by_key[key]
      end

      #
      # Every unit the index resolves, in the order its records were read
      #
      # @return [Array<Relaton::Org::Index::Group>]
      def groups
        @groups
      end

      #
      # The units more than one register holds: those whose records carry
      # more than one body in their register URIs, counted one per unit and
      # not one per record
      #
      # @return [Integer]
      def cross_register_units
        @groups.count { |group| bodies_of(group).uniq.length > 1 }
      end

      #
      # The group keys of the units a unit states as its parents, through every
      # record of it; the parentage an organization states is no edge
      #
      # @param key [String]
      # @return [Array<String>]
      def parent_keys_of(key)
        edges(:parent)[key] || EMPTY
      end

      #
      # The group keys of the units a unit is a parent of
      #
      # @param key [String]
      # @return [Array<String>]
      def child_keys_of(key)
        edges(:child)[key] || EMPTY
      end

      #
      # The units a unit is under, computed from its parents through the
      # records and cached
      #
      # @param key [String]
      # @return [Array<String>]
      def ancestor_keys_of(key)
        @ancestors ||= {}
        @ancestors[key] ||= reachable(key) { |k| parent_keys_of(k) }
      end

      #
      # The units under a unit, the transitive closure of the reverse edge,
      # computed and cached
      #
      # @param key [String]
      # @return [Array<String>]
      def descendant_keys_of(key)
        @descendants ||= {}
        @descendants[key] ||= reachable(key) { |k| child_keys_of(k) }
      end

      #
      # The paths of a unit, one per parent: through the record the parentage
      # resolves to where the index holds it, ending at the parentage as it is
      # stated where it resolves to nothing, and at the unit where the
      # parentage would return to a unit already on the path. Computed and
      # cached; a path is an array of records and stated unit references.
      #
      # @param key [String]
      # @return [Array<Array>]
      def paths_of(key)
        @paths ||= {}
        @paths[key] ||= paths_from(key, { key => true })
      end

      #
      # The units an unit's events state as its successors, and the units
      # whose events state it as their predecessor. A successor the index
      # resolves is given as its group; one it does not is given as the
      # reference the event states it by.
      #
      # @param key [String]
      # @return [Array]
      def successor_nodes_of(key)
        event_nodes(:successor)[key] || EMPTY
      end

      #
      # The units an unit's events state as its predecessors, and the units
      # whose events state it as their successor: the reverse edges
      #
      # @param key [String]
      # @return [Array]
      def predecessor_nodes_of(key)
        event_nodes(:predecessor)[key] || EMPTY
      end

      private

      def file_records
        @records.each { |record| file_record(record) }
      end

      def file_record(record)
        if @by_id.key?(record.id)
          raise Error, "the register holds #{record.id} twice"
        end

        @by_id[record.id] = record
        file_identifiers(record)
      end

      # Every identifier of a record, filed under the pair its scheme and its
      # notation make: the identity a pair carries is read from the record's
      # canonical flag and its validity, never from the pair alone
      def file_identifiers(record)
        record.identifiers.each do |identifier|
          next unless identifier.scheme && identifier.notation

          key = identity_key(identifier.scheme, identifier.notation)
          @identities[key][record.id] = identifier
        end
      end

      # The maps a lookup reads, built once the units are resolved: the whole
      # canonical notations, the local designations the canonical notations
      # carry (the part after the last slash, which names a unit inside its
      # parent and which OIML states again as its derived lookup attributes),
      # every notation any record states, and every scheme-notation pair
      def file_lookups
        init_lookups
        @records.each { |record| file_lookup_record(record) }
        dedupe_lookups
      end

      def init_lookups
        @canonical_whole = lookup_map
        @canonical_local = lookup_map
        @any_whole = lookup_map
        @by_scheme = lookup_map
      end

      def lookup_map
        Hash.new { |hash, key| hash[key] = [] }
      end

      def dedupe_lookups
        maps = [@canonical_whole, @canonical_local, @any_whole, @by_scheme]
        maps.each do |map|
          map.transform_values! { |groups| groups.uniq(&:key) }
        end
      end

      def file_lookup_record(record)
        group = @group_of_by_id[record.id]
        record.identifiers.each do |identifier|
          next unless identifier.scheme && identifier.notation

          file_lookup_identifier(group, identifier)
        end
      end

      def file_lookup_identifier(group, identifier)
        notation = identifier.notation.downcase
        @by_scheme[identity_key(identifier.scheme, notation)] << group
        @any_whole[notation] << group
        return unless identifier.canonical

        @canonical_whole[notation] << group
        local = local_designation(notation)
        @canonical_local[local] << group if local
      end

      # The records that share an identifier of the same scheme with the same
      # notation are one unit, however many registers hold it: the ISO record
      # and the IEC record of ISO/IEC JTC 1 both carry the ISO reference of
      # the joint committee, so they resolve to one unit of two records. The
      # pair joins records only where it is canonical in at least one of the
      # two joined, and only where their stated validity overlaps: a derived
      # lookup attribute (OIML's oiml-tc and oiml-sc) joins nothing, and a
      # designation reused across periods (ITU-R WP 6B) joins nothing. The
      # identity is read case-insensitively, as a query names it.
      def resolve_groups
        parent = identity_parents
        @group_of_by_id = {}
        @group_by_key = {}
        by_root = @records.group_by { |record| root_of(parent, record.id) }
        @groups = by_root.values.map { |unit| group_of_records(unit) }
      end

      def identity_parents
        parent = Hash.new { |hash, key| hash[key] = key }
        @identities.each_value do |by_record|
          by_record.to_a.combination(2) do |(one_id, one), (other_id, other)|
            join_on_identifier(parent, one_id, one, other_id, other)
          end
        end
        parent
      end

      def join_on_identifier(parent, one_id, one, other_id, other)
        canonical = one.canonical || other.canonical
        return unless canonical && validity_overlaps?(one.valid, other.valid)

        union(parent, one_id, other_id)
      end

      def group_of_records(unit_records)
        group = Group.new(records: unit_records,
                          canonical: canonical_of(unit_records))
        unit_records.each { |record| @group_of_by_id[record.id] = group }
        @group_by_key[group.key] = group
        group
      end

      # The canonical record of a unit is the one whose register mints the
      # identifier the other records refer to: the one that holds an
      # identifier another record holds too as its canonical identifier. Where
      # several records do, or none does, the record with the least register
      # URI is canonical, so the answer never depends on the order the files
      # were read in.
      def canonical_of(unit_records)
        minting = unit_records.select do |record|
          record.identifiers.any? do |identifier|
            identifier.canonical && shared_identifier?(identifier)
          end
        end
        (minting.length == 1 ? minting : unit_records).min_by(&:id)
      end

      def shared_identifier?(identifier)
        return false unless identifier.scheme && identifier.notation

        @identities[identity_key(identifier.scheme,
                                 identifier.notation)].length > 1
      end

      def identity_key(scheme, notation)
        [scheme, notation.downcase]
      end

      # Whether the validity two records state for an identifier overlaps. A
      # validity one side states no bound on is open, so the two records are
      # kept apart only where both state bounds that do not meet; a record
      # that states no validity at all is compatible with every other.
      def validity_overlaps?(one, other)
        one_from, one_to = validity_span(one)
        other_from, other_to = validity_span(other)
        (one_to.nil? || other_from.nil? || one_to >= other_from) &&
          (other_to.nil? || one_from.nil? || other_to >= one_from)
      end

      # The first and the last day a validity covers, at the precision its
      # bounds state; nil where a bound is open
      def validity_span(validity)
        return [nil, nil] unless validity

        [validity.from && first_day(validity.from),
         validity.to && last_day(validity.to)]
      end

      def first_day(stated)
        match = VALIDITY_PATTERN.match(stated.to_s)
        return nil unless match

        ::Date.new(match[1].to_i, match[2]&.to_i || 1, match[3]&.to_i || 1).jd
      end

      def last_day(stated)
        match = VALIDITY_PATTERN.match(stated.to_s)
        return nil unless match

        year, month, day = match.captures
        return end_of_month(year, 12) unless month
        return end_of_month(year, month) unless day

        end_of_day(year, month, day)
      end

      def end_of_month(year, month)
        ::Date.new(year.to_i, month.to_i, -1).jd
      end

      def end_of_day(year, month, day)
        ::Date.new(year.to_i, month.to_i, day.to_i).jd
      end

      def union(parent, one, other)
        root_one = root_of(parent, one)
        root_other = root_of(parent, other)
        parent[root_other] = root_one if root_one != root_other
      end

      def root_of(parent, id)
        while parent[id] != id
          parent[id] = parent[parent[id]]
          id = parent[id]
        end
        id
      end

      def bodies_of(group)
        pattern = %r{\Ahttps://relaton\.org/units/([^/]+)}
        group.records.map { |record| record.id[pattern, 1] }
      end

      def edges(direction)
        build_edges unless @parent_edges
        direction == :parent ? @parent_edges : @child_edges
      end

      # The parentage of every record, resolved to the group the parent's
      # reference or identifier names; a parentage that names an organization,
      # or a unit nothing states, is no edge between records
      def build_edges
        parents = Hash.new { |hash, key| hash[key] = [] }
        children = Hash.new { |hash, key| hash[key] = [] }
        @records.each { |record| parent_edges_of(record, parents, children) }
        @parent_edges = sorted_edges(parents)
        @child_edges = sorted_edges(children)
      end

      def parent_edges_of(record, parents, children)
        from = @group_of_by_id[record.id].key
        record.parents.each do |parentage|
          next unless parentage.unit

          edge_of(parentage, from, parents, children)
        end
      end

      def edge_of(parentage, from, parents, children)
        to = resolve_group(parentage.unit)
        return if to.nil? || to.key == from

        parents[from] << to.key
        children[to.key] << from
      end

      def sorted_edges(node_keys)
        node_keys.transform_values { |keys| keys.uniq.sort }
      end

      # The group a unit reference names: by the register URI it states, or by
      # the scheme and notation an identifier of the index holds
      def resolve_group(unit_ref)
        return nil unless unit_ref

        by_reference(unit_ref) || by_identity(unit_ref)
      end

      def by_reference(unit_ref)
        @group_of_by_id[unit_ref.ref] if unit_ref.ref
      end

      def by_identity(unit_ref)
        return nil unless unit_ref.scheme && unit_ref.notation

        groups_of_identity(identity_key(unit_ref.scheme, unit_ref.notation))
      end

      def groups_of_identity(identity)
        record_ids = @identities[identity].keys
        return nil if record_ids.empty?

        keys = record_ids.map { |record_id| @group_of_by_id[record_id].key }
        @group_by_key[keys.first] if keys.uniq.length == 1
      end

      # The units a bare notation names: the whole canonical notations and the
      # local designations of the canonical notations, and the notations no
      # record states canonically only where no canonical notation answers
      def groups_of_notation(id)
        notation = id.to_s.downcase
        canonical = @canonical_whole[notation] + @canonical_local[notation]
        canonical = canonical.uniq(&:key)
        canonical.empty? ? @any_whole[notation] : canonical
      end

      # The units that state a notation in a scheme
      def groups_of_scheme(scheme, notation)
        @by_scheme[identity_key(scheme, notation.to_s)]
      end

      # The scheme and the units the error of an ambiguous lookup names, so the
      # caller sees which body's notation answered where
      def describe_groups(candidates, id, scheme)
        candidates.map do |group|
          "#{group.key} (#{schemes_of(group, id, scheme).join(', ')})"
        end.join(", ")
      end

      # The schemes the records of a unit state a notation by, or the scheme
      # the lookup qualified it by
      def schemes_of(group, id, scheme)
        return [scheme] if scheme

        notation = id.to_s.downcase
        group.records.flat_map do |record|
          record.identifiers.filter_map do |identifier|
            scheme_stating(identifier, notation)
          end
        end.uniq.sort
      end

      def scheme_stating(identifier, notation)
        return nil unless identifier.scheme && identifier.notation

        stated = identifier.notation.downcase
        return identifier.scheme if stated == notation
        return nil unless identifier.canonical

        identifier.scheme if local_designation(stated) == notation
      end

      # The designation a unit is known by inside its parent: the part after
      # the last slash of its canonical notation, which names it there and
      # nowhere else. A notation without a slash is already a whole notation.
      def local_designation(notation)
        parts = notation.split("/")
        return nil if parts.length < 2 || parts.last.to_s.empty?

        parts.last
      end

      def reachable(key)
        seen = { key => true }
        frontier = yield(key).dup
        until frontier.empty?
          next_key = frontier.pop
          next if seen.key?(next_key)

          seen[next_key] = true
          frontier.push(*yield(next_key))
        end
        seen.keys - [key]
      end

      def paths_from(key, on_path)
        node = @group_by_key[key].canonical
        parents = parent_nodes_of(key)
        return [[node]] if parents.empty?

        parents.flat_map { |parent| path_branches(node, parent, on_path) }
      end

      def path_branches(node, parent, on_path)
        return [[node, parent]] unless parent.is_a?(Group)
        return [[node, parent.canonical]] if on_path.key?(parent.key)

        paths_from(parent.key, on_path.merge(parent.key => true))
          .map { |tail| [node, *tail] }
      end

      # The parents of a unit as paths state them: the group each parentage
      # resolves to, and the parentage itself where it resolves to nothing
      def parent_nodes_of(key)
        group = @group_by_key[key]
        refs = group.records.flat_map do |record|
          record.parents.filter_map(&:unit)
        end
        refs.filter_map { |unit_ref| parent_node(unit_ref, key) }
      end

      def parent_node(unit_ref, key)
        resolved = resolve_group(unit_ref)
        if resolved
          resolved unless resolved.key == key
        else
          unit_ref
        end
      end

      def event_nodes(direction)
        build_event_edges unless @successor_nodes
        direction == :successor ? @successor_nodes : @predecessor_nodes
      end

      # The edges of the events: an event on a record that states successors
      # runs from its unit to them, and one that states predecessors runs from
      # them to its unit, so the timeline answers navigation in both
      # directions from the events the records state. A unit an event names
      # that resolves to nothing is kept as the reference the event states it
      # by, on the side the edge runs from.
      def build_event_edges
        @successor_nodes = {}
        @predecessor_nodes = {}
        @records.each { |record| event_edges_of(record) }
        @successor_nodes.transform_values!(&:uniq)
        @predecessor_nodes.transform_values!(&:uniq)
      end

      def event_edges_of(record)
        from = @group_of_by_id[record.id]
        record.events.each do |event|
          event.successors.each { |ref| link(from, resolve_group(ref) || ref) }
          event.predecessors.each do |ref|
            link(resolve_group(ref) || ref, from)
          end
        end
      end

      def link(from_node, to_node)
        from_key = group_key_of(from_node)
        to_key = group_key_of(to_node)
        return if from_key && from_key == to_key

        edge_map(:successor, from_key) << to_node if from_key
        edge_map(:predecessor, to_key) << from_node if to_key
      end

      def edge_map(direction, key)
        map = direction == :successor ? @successor_nodes : @predecessor_nodes
        map[key] ||= []
      end

      def group_key_of(node)
        node.is_a?(Group) ? node.key : nil
      end
    end
  end
end
