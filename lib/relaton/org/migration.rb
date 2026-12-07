# frozen_string_literal: true

module Relaton
  module Org
    # Moves a unit-to-unit fact that a record states as a liaison into the
    # relations of the record (the critique's D4): a liaison whose type is a
    # shared value of the functions scheme — BSI's three mirror committees
    # carry `mirror-of` there, and the liaison scheme holds no such value — is
    # a relation, with the same target and validity, and leaves the liaisons.
    # The records of a register directory are read, moved and written back in
    # place.
    #
    #   Relaton::Org::Migration.run("register/bsi")
    module Migration
      # What a run moved
      Result = Struct.new(:records, :relations, keyword_init: true) do
        def to_s
          "#{relations} relations on #{records} records"
        end
      end

      class << self
        #
        # Moves the liaisons whose type is a document function into relations
        #
        # @param dir [String] the directory of unit records
        # @return [Relaton::Org::Migration::Result]
        def run(dir)
          result = Result.new(records: 0, relations: 0)
          records_in(dir).each { |path, unit| apply(path, unit, result) }
          result
        end

        private

        def apply(path, unit, result)
          moved = move(unit)
          return if moved.zero?

          result.records += 1
          result.relations += moved
          File.write(path, unit.to_yaml, encoding: "UTF-8")
        end

        # The number of liaisons the run moved on a record
        def move(unit)
          moving = unit.liaisons.select { |liaison| function?(liaison.type) }
          return 0 if moving.empty?

          add_relations(unit, moving)
          unit.liaisons = unit.liaisons - moving
          moving.length
        end

        def add_relations(unit, moving)
          unit.relations = unit
            .relations + moving.map { |liaison| relation_of(liaison) }
        end

        def relation_of(liaison)
          Unit::Relation.new(type: liaison.type, unit: liaison.target,
                             valid: liaison.valid)
        end

        def records_in(dir)
          Dir[File.join(dir, "**", "*.yaml")].map do |path|
            [path, Unit.from_yaml(File.read(path, encoding: "UTF-8"))]
          end
        end

        # Whether a liaison type is a document function, and so a relation and
        # not a liaison
        def function?(type)
          Schemes.shared(:functions).include?(type)
        end
      end
    end
  end
end
