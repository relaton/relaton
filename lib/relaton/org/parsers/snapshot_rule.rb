# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      # The snapshot rule every parser applies to a unit the new snapshot no
      # longer states: the record keeps the history it held, the assignment in
      # force is closed at the snapshot date, and the inferred assignment and
      # the inferred event are dated by the snapshot that first missed the unit.
      # Closing the earlier assignment is what makes the date query answer the
      # conclusion from the snapshot date onward (the critique's D7): without
      # it the open earlier assignment covers every date and masks the
      # conclusion the record states.
      module SnapshotRule
        module_function

        #
        # The statuses of a record as a conclusion at a date leaves them: the
        # assignment in force closed at the date, and every assignment before
        # it as the record states it
        #
        # @param unit [Relaton::Org::Unit] the record the snapshot dropped
        # @param at [String] the date of the snapshot that missed it
        # @return [Array<Relaton::Org::Unit::StatusAssignment>]
        def closed_statuses(unit, at)
          statuses = unit.status
          last = statuses.last
          return statuses unless last && last.valid&.to.nil?

          closed = last.dup
          closed.valid = Unit::Validity.new(from: last.valid&.from, to: at)
          statuses[0...-1] + [closed]
        end

        #
        # The record of a unit a snapshot no longer states: the record the
        # register held, with the statuses closed at the snapshot date and the
        # inferred assignment added, the event that concludes it, and the
        # sources the snapshot read
        #
        # @param earlier [Relaton::Org::Unit] the record the snapshot dropped
        # @param at [String] the date of the snapshot that missed it
        # @param assignment [Relaton::Org::Unit::StatusAssignment] the status
        #   the pair of snapshots infers
        # @param event [Relaton::Org::Unit::Event] the event that concludes it
        # @param sources [Array<Relaton::Org::Unit::Source>] the sources the
        #   snapshot read
        # @return [Relaton::Org::Unit]
        def conclude(earlier, at, assignment:, event:, sources: [])
          concluded = earlier.dup
          concluded.status = closed_statuses(earlier, at) + [assignment]
          concluded.events = earlier.events + [event]
          concluded.sources = earlier.sources + sources
          concluded
        end
      end
    end
  end
end
