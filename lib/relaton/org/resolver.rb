# frozen_string_literal: true

module Relaton
  module Org
    # The resolution of a unit reference to the unit record it names
    # (relaton/relaton#680): the reference a bibliographic subdivision
    # carries, answered through the query surface over the register. The
    # lookup is qualified by the scheme the reference states; a dated
    # reference names the unit the register's records state is current at the
    # date, so a designation a body reuses across periods answers the record
    # current then.
    #
    #   resolver = Relaton::Org::Resolver.new(query)
    #   resolver.resolve(Relaton::Org::Unit::UnitRef.new(
    #     scheme: "iso-reference", notation: "ISO/TC 1"))
    #   # => #<Relaton::Org::Unit ...>
    #   resolver.resolve(Relaton::Org::Unit::UnitRef.new(
    #     scheme: "itu-r-wp", notation: "WP 6B", at: "2024-01-01"))
    #   # => the 2023 record of the designation
    class Resolver
      # A reference the register does not resolve to one unit: no unit states
      # it, or several do and the reference does not say which
      class Unresolved < Error
        attr_reader :reference, :candidates

        # @param reference [Relaton::Org::Unit::UnitRef] the reference
        # @param candidates [Array<String>] the register URIs of the units the
        #   notation names, where several match
        # @param reason [String, nil] the query's own account of the failure
        def initialize(reference, candidates: [], reason: nil)
          @reference = reference
          @candidates = candidates
          super(compose(reason))
        end

        private

        def compose(reason)
          if candidates.any?
            return "#{designation} names several units: " \
                   "#{candidates.join(', ')}"
          end

          stated = "#{designation} names no unit in the register"
          reason ? "#{stated}: #{reason}" : stated
        end

        def designation
          stated = [reference&.scheme, reference&.notation].compact.join(" ")
          stated = "the reference" if stated.empty?
          reference&.at ? "#{stated} at #{reference.at}" : stated
        end
      end

      # @param query [Relaton::Org::Query]
      def initialize(query)
        @query = query
      end

      #
      # The unit record a unit reference names
      #
      # @param reference [Relaton::Org::Unit::UnitRef] the reference: the
      #   notation, in its scheme, and the date the unit is meant where it is
      #   dated
      # @return [Relaton::Org::Unit] the canonical record of the unit
      # @raise [Relaton::Org::Resolver::Unresolved] where the reference states
      #   no notation, or the register holds no unit it names, or several and
      #   the reference does not say which
      def resolve(reference)
        if reference&.notation.to_s.empty?
          raise Unresolved.new(reference, reason: "no notation is stated")
        end

        reference.at ? dated(reference) : undated(reference)
      end

      private

      def undated(reference)
        unit, failure = attempt do
          @query.find(reference.notation, scheme: reference.scheme)
        end
        return unit if unit

        raise unresolved(reference, failure)
      end

      def dated(reference)
        state, failure = attempt do
          @query.at(reference.notation, reference.at)
        end
        return state.record if state&.record && states?(state, reference)

        raise unresolved(reference, failure)
      end

      # The unit current at the date must be the one the reference names: its
      # identifiers of the date state the notation in the reference's scheme
      def states?(state, reference)
        return true unless reference.scheme

        state.identifiers.any? do |identifier|
          identifier.scheme.to_s.casecmp?(reference.scheme) &&
            identifier.notation.to_s.casecmp?(reference.notation)
        end
      end

      def unresolved(reference, failure)
        Unresolved.new(
          reference,
          candidates: candidates_of(reference),
          reason: failure&.message,
        )
      end

      # The units the notation names, for the error of a reference that
      # resolves to none or to several
      def candidates_of(reference)
        @query.index.groups_of(reference.notation.to_s,
                               scheme: reference.scheme).map(&:key)
      rescue Error
        []
      end

      # The query answers a record or raises its own error; the resolver turns
      # either into a value or the error it answers with
      def attempt
        [yield, nil]
      rescue Error => e
        [nil, e]
      end
    end
  end
end
