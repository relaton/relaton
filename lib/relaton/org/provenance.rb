# frozen_string_literal: true

module Relaton
  module Org
    # Makes the provenance of a record's facts per fact, where the record
    # states what the fact was read from (the critique's D5): every fact of a
    # record whose sources hold one entry — the feed, the page, the fetch time
    # and the digest — gains that source, so a fact names what it was read
    # from whether it travels alone or with its record. A record that carries
    # several sources names no fact's source, because which fact rested on
    # which reading is not stated by the record; such records are counted for
    # the run to report. The statuses a parser stamps already and the facts a
    # record already stamps are left as they stand.
    #
    #   Relaton::Org::Provenance.run("register/bsi")
    module Provenance
      # What a run stamped
      Result = Struct.new(:records, :facts, :mixed, keyword_init: true) do
        def to_s
          "#{facts} facts on #{records} records" +
            (mixed.positive? ? ", #{mixed} records carry several sources" : "")
        end
      end

      COLLECTION_FACTS = %i[identifiers names abbreviations parents members
                            posts secretariats liaisons relations scope
                            contacts events status].freeze
      SINGLE_FACTS = %i[kind charter].freeze

      class << self
        #
        # Stamps the facts of every record the register states from the one
        # source the record names
        #
        # @param dir [String] the directory of unit records
        # @return [Relaton::Org::Provenance::Result]
        def run(dir)
          result = Result.new(records: 0, facts: 0, mixed: 0)
          records_in(dir).each { |path, unit| apply(path, unit, result) }
          result
        end

        private

        def apply(path, unit, result)
          sources = sources_of(unit)
          if sources.length > 1
            result.mixed += 1
            return
          end
          return if sources.empty?

          write(path, unit, sources.first, result)
        end

        def write(path, unit, source, result)
          stamped = stamp(unit, source)
          return if stamped.zero?

          result.records += 1
          result.facts += stamped
          File.write(path, unit.to_yaml, encoding: "UTF-8")
        end

        # The distinct sources the record holds, by where and when each was
        # read and not by which fact holds it: the record's own sources and
        # the ones its facts already name. A source that states no digest is
        # the reading its feed, page and time identify, not a second one.
        def sources_of(unit)
          ([unit.sources] + facts_of(unit).map(&:source))
            .flatten.compact.uniq { |source| key_of(source) }
        end

        def key_of(source)
          [source.feed, source.page, source.at]
        end

        def stamp(unit, source)
          facts_of(unit).count do |fact|
            next false if fact.source

            fact.source = source
            true
          end
        end

        def facts_of(unit)
          COLLECTION_FACTS.flat_map { |name| unit.public_send(name).to_a } +
            SINGLE_FACTS.filter_map { |name| unit.public_send(name) }
        end

        def records_in(dir)
          Dir[File.join(dir, "**", "*.yaml")].map do |path|
            [path, Unit.from_yaml(File.read(path, encoding: "UTF-8"))]
          end
        end
      end
    end
  end
end
