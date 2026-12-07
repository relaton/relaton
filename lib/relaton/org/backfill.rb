# frozen_string_literal: true

module Relaton
  module Org
    # Backfills the one convention for the validity of an inferred status (the
    # critique's D8): an inferred assignment holds from the date of the
    # snapshot that states it, so a record whose inferred assignment states no
    # valid.from gains the fetch time of the source it was read from. The
    # records of a register directory are read, filled and written back in
    # place; a record that states no source time is left as it is.
    #
    #   Relaton::Org::Backfill.run("register/iho")
    module Backfill
      # What a run filled
      Result = Struct.new(:records, :assignments, keyword_init: true) do
        def to_s
          "#{assignments} assignments on #{records} records"
        end
      end

      class << self
        #
        # Fills valid.from on the inferred statuses of a directory's records
        #
        # @param dir [String] the directory of unit records
        # @return [Relaton::Org::Backfill::Result]
        def run(dir)
          records = 0
          assignments = 0
          records_in(dir).each do |path, unit|
            filled = fill(unit)
            next if filled.zero?

            records += 1
            assignments += filled
            File.write(path, unit.to_yaml, encoding: "UTF-8")
          end
          Result.new(records: records, assignments: assignments)
        end

        private

        def records_in(dir)
          Dir[File.join(dir, "**", "*.yaml")].map do |path|
            [path, Unit.from_yaml(File.read(path, encoding: "UTF-8"))]
          end
        end

        # The number of assignments the run filled on a record
        def fill(unit)
          at = source_time_of(unit)
          return 0 unless at

          unit.status.count { |assignment| fill_assignment?(assignment, at) }
        end

        def fill_assignment?(assignment, at)
          return false unless assignment.certainty == "inferred"
          return false if assignment.valid&.from

          assignment.valid = Unit::Validity.new(
            from: at, to: assignment.valid&.to,
          )
          true
        end

        # The fetch time of the source the record's status was read from: the
        # assignment's own source where it states one, and else the latest
        # source of the record
        def source_time_of(unit)
          times = unit.status.filter_map(&:source).filter_map(&:at) +
            unit.sources.filter_map(&:at)
          times.max
        end
      end
    end
  end
end
