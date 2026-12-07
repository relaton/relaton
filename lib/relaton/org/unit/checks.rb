# frozen_string_literal: true

module Relaton
  module Org
    class Unit < Lutaml::Model::Serializable
      # Reports the assignments of a record that no scheme of
      # Relaton::Org::Schemes supports: a kind that is not a concept of the
      # kinds scheme, a status that is not a shared status, and so on for member
      # roles, event types and liaison types. Nothing raises on its own: a
      # register holds many records and reports them together.
      module Checks
        # A fact of a record no scheme supports, with where it sits.
        Finding = Struct.new(:at, :message, keyword_init: true) do
          def to_s
            "#{at}: #{message}"
          end
        end

        #
        # The findings of a record, in the order the record states its facts
        #
        # @return [Array<Relaton::Org::Unit::Checks::Finding>]
        def diagnostics
          kind_findings + assignment_findings + validity_findings +
            relation_findings + provenance_findings
        end

        #
        # The record itself, or every finding raised together
        #
        # @return [Relaton::Org::Unit]
        # @raise [Relaton::Org::Error]
        def validate!
          findings = diagnostics
          raise Relaton::Org::Error, findings.join("\n") if findings.any?

          self
        end

        private

        def kind_findings
          return [] unless kind

          concept_findings + value_findings
        end

        # The body's own term for the kind of unit, and the shared concept the
        # record says it maps to
        def concept_findings
          concept = Schemes.resolve(:kinds, kind.scheme, kind.concept, at: id)
          if concept.is_a?(Schemes::Diagnostic)
            return [finding("kind.concept", concept.to_s)]
          end

          shared_findings_for(concept)
        end

        def shared_findings_for(concept)
          return [] if kind.shared.nil? || concept == kind.shared

          [finding("kind.shared", mismatch_of(concept))]
        end

        def mismatch_of(concept)
          "the #{kind.scheme} kinds map #{kind.concept.inspect} to " \
            "#{concept.inspect}, not #{kind.shared.inspect}"
        end

        def value_findings
          [
            unknown(:kinds, "kind.shared", kind.shared, Schemes.concepts),
            unknown(:kinds, "kind.duration", kind.duration, Schemes.durations),
          ].compact
        end

        # A post's role is read against member_roles as a membership's is: part
        # 1 carries the post roles there, chair, secretary, convener and
        # liaison manager beside the member roles. A title a body gives an
        # officer that the scheme does not hold is reported here, not widened
        # there.
        def assignment_findings
          [
            *items_unknown(:status, "status", status, &:status),
            *parentage_findings,
            *items_unknown(:member_roles, "members", members, &:role),
            *items_unknown(:member_roles, "posts", posts, &:role),
            *items_unknown(:event_types, "events", events, &:type),
            *items_unknown(:liaison_types, "liaisons", liaisons, &:type),
            *items_unknown(:functions, "relations", relations, &:type),
          ]
        end

        # One convention for the validity of an inferred status (the critique's
        # D8): the assignment in force holds from the date of the snapshot that
        # states it and never ends, because the inference holds until a later
        # snapshot states otherwise. An earlier assignment a later one
        # supersedes may end where the later one begins, which is what the
        # snapshot rule does to it, so only the assignment in force is read.
        def validity_findings
          last = status.last
          return [] unless last&.certainty == "inferred"

          fault = validity_fault_of(last)
          fault ? [finding("status[#{status.length - 1}]", fault)] : []
        end

        def validity_fault_of(assignment)
          valid = assignment.valid
          unless valid&.from
            return "an inferred status states no valid.from: the snapshot " \
                   "date belongs on the assignment"
          end

          return nil unless valid.to

          "an inferred status states a valid.to (#{valid.to}): only a " \
            "stated status may end"
        end

        # A relation is a unit-to-unit fact of the functions vocabulary, and
        # its target is the unit it relates to or the organization, never both
        def relation_findings
          relations.each_with_index.flat_map do |relation, index|
            stated = [relation.unit, relation.organization].compact
            fault = if stated.empty?
                      "states neither a unit nor an organization"
                    elsif stated.length == 2
                      "states both a unit and an organization"
                    end
            fault ? [finding("relations[#{index}]", fault)] : []
          end
        end

        # A record states how it was built: a hand-built record that states no
        # generated_by is reported, not refused
        def provenance_findings
          return [] if generated_by

          [finding("generated_by", "states no generated_by: the relaton " \
                                   "version, the parser and the run time")]
        end

        # A parent is the unit a subcommittee is under or the organization a
        # joint committee is a committee of, and one parentage states one of
        # them
        def parentage_findings
          parents.each_with_index.filter_map do |parent, index|
            fault = parentage_fault_of(parent)
            finding("parents[#{index}]", fault) if fault
          end
        end

        def parentage_fault_of(parent)
          stated = [parent.unit, parent.organization].compact
          return "states neither a unit nor an organization" if stated.empty?

          "states both a unit and an organization" if stated.length == 2
        end

        def items_unknown(scheme, attribute, items)
          known = Schemes.shared(scheme)
          items.each_with_index.filter_map do |item, index|
            unknown(scheme, "#{attribute}[#{index}]", yield(item), known)
          end
        end

        def unknown(scheme, position, term, known)
          return if known.include?(term)

          finding(position,
                  "#{term.inspect} is not a shared value of #{scheme} " \
                  "v#{Schemes.version(scheme)}")
        end

        def finding(position, message)
          Finding.new(at: [id, position].compact.join(" "), message: message)
        end
      end
    end
  end
end
