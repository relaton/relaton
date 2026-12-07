# frozen_string_literal: true

require "fileutils"

module Relaton
  module CommonProfile
    module Converters
      # Writes one {Organization} document per unit of the organizational
      # register of relaton (relaton/org-units-data), which holds one
      # +Relaton::Org::Unit+ record per unit as one YAML file. The reader
      # needs the org namespace loaded, which the rake task does.
      #
      # The identifier of a document is the uid of the unit, unchanged: the
      # register declares those stable. The document is written at
      # <out>/<body>/<key>.jsonld, from the last two segments of the uid
      # (https://relaton.org/units/itu-t/tsag becomes itu-t/tsag.jsonld).
      #
      # A unit presents itself under several names over several intervals, so
      # it states one information entry per interval its names hold for, the
      # entry that applies at present first -- as the profile states them. The
      # abbreviation, the description and the type of the unit belong to every
      # entry, because the register states each of them once for the unit.
      #
      # The type of a unit in the profile is +group+, and +division+ where the
      # unit is one of the governing organs the kinds scheme groups in its
      # governance family: the assemblies, councils, boards, committees,
      # bureaux and secretariats that administer a body rather than do its
      # work. The family is read from the scheme, so a concept the scheme adds
      # to the family needs no change here.
      #
      # The events of a record state what the profile states with the members
      # it has no other source for: a merger states the organizations that
      # succeed and precede the unit, a conclusion states the date the unit was
      # dissolved on, and a renaming with one successor states the organization
      # the unit was renamed to. Every event of another type is set aside.
      # The members, posts, secretariats, liaisons, relations, charters and
      # contacts of a record are deferred: the persons wave carries them.
      class FromRegister
        # The family of the kinds scheme whose concepts are divisions of their
        # body rather than groups that do its work
        GOVERNANCE_FAMILY = "governance"

        # The OrganizationType of the profile a unit is written with
        GROUP_TYPE = "group"
        DIVISION_TYPE = "division"

        # The event types of the register the profile states a member for
        MERGER = "merger"
        CONCLUSION = "conclusion"
        RENAMING = "renaming"

        # The collections of a record the persons wave carries, each entry of
        # which a conversion defers
        DEFERRED = %i[members posts secretariats liaisons relations contacts]
          .freeze

        # The directory of a register that holds what a body was read as,
        # which holds no unit record
        READINGS = "readings"

        # The collections of a record whose entries state a source of their
        # own, which the profile states once per document
        SOURCED = %i[names abbreviations identifiers scope status events
                     parents].freeze

        class << self
          #
          # Writes one organization document per unit record of a register
          #
          # @param dir [String] the root of the register
          # @param out [String] the directory to write into
          # @return [Report]
          def convert(dir, out)
            new.convert(dir, out)
          end
        end

        #
        # Writes one organization document per unit record of a register
        #
        # @param dir [String] the root of the register
        # @param out [String] the directory to write into
        # @return [Report]
        def convert(dir, out)
          report = Report.new
          @paths = {}
          records_in(dir).each { |unit| convert_unit(unit, out, report) }
          report
        end

        private

        # Writes the document of one unit record, where its uid places it in a
        # directory of its own
        #
        # @param unit [Relaton::Org::Unit]
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        def convert_unit(unit, out, report)
          body, key = directory_of(unit.id)
          return report.set_aside!("records stating no uid") unless body && key

          write(organization_of(unit, report), out, body, key, report)
        end

        # The unit records of a register root, in name order
        #
        # @param dir [String]
        # @return [Array<Relaton::Org::Unit>]
        def records_in(dir)
          record_files(dir).map { |path| read_unit(path) }
        end

        # The files of a register root that hold a unit record, in name order
        #
        # @param dir [String]
        # @return [Array<String>]
        def record_files(dir)
          files = Dir[File.join(dir, "**", "*.yaml")]
          files.sort.reject { |path| readings?(path) }
        end

        # One record file as a unit record
        #
        # @param path [String]
        # @return [Relaton::Org::Unit]
        def read_unit(path)
          Relaton::Org::Unit.from_yaml(File.read(path, encoding: "UTF-8"))
        end

        # Whether a path is inside a directory that holds no unit record: a
        # directory of what a body was read as, or a hidden one
        #
        # @param path [String]
        # @return [Boolean]
        def readings?(path)
          path.split(File::SEPARATOR).any? do |segment|
            segment == READINGS || segment.start_with?(".")
          end
        end

        # The directory and the file name a uid places a document at
        #
        # @param uid [String, nil]
        # @return [Array<String>]
        def directory_of(uid)
          uid.to_s.split("/").reject(&:empty?).last(2)
        end

        # The organization document of a unit record
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Organization]
        def organization_of(unit, report)
          report_facts(unit, report)
          Organization.new(attributes_of(unit, report))
        end

        # Every member of the document a unit record states
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def attributes_of(unit, report)
          {
            uid: unit.id, information: information_of(unit, report),
            parent: parents_of(unit, report),
            identifiers: identifiers_of(unit, report),
            kind: kind_of(unit), status: statuses_of(unit, report),
            sources: sources_of(unit)
          }.merge(events_of(unit, report))
        end

        # The information entries of a unit, one per interval its names hold
        # for, the entry that applies at present first
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<OrganizationalInformation>]
        def information_of(unit, report)
          groups = name_groups(unit)
          report.set_aside!("records stating no name") if groups.empty?
          description = description_of(unit, report)
          groups.map do |interval, names|
            information_entry(unit, names, interval, description, report)
          end
        end

        # One information entry of a unit: the names of one interval, the
        # abbreviation that holds for it, the description and the type of the
        # unit, and the interval itself
        #
        # @param unit [Relaton::Org::Unit]
        # @param names [Array<Relaton::Org::Unit::Name>]
        # @param interval [Array<String, nil>]
        # @param description [LocalizedText, nil]
        # @param report [Report]
        # @return [OrganizationalInformation]
        def information_entry(unit, names, interval, description, report)
          OrganizationalInformation.new(
            name: text_of(names),
            abbreviation: text_of(matching(unit.abbreviations, interval)),
            description: description, type: type_of(unit),
            validity: validity_from(interval.first, interval.last, report)
          )
        end

        # The names of a unit grouped by the interval they hold for, the group
        # that applies at present first and the latest of the rest after it
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Array(Array(String, nil), Array<Relaton::Org::Unit::Name>)]
        def name_groups(unit)
          unit.names.group_by { |name| [name.valid&.from, name.valid&.to] }
            .sort_by { |interval, _names| order_of(interval) }
        end

        # The key a group of names is ordered by: the names that apply at
        # present before the ones that ceased to, a dated group before an
        # undated one, and the latest of them first
        #
        # @param interval [Array<String, nil>]
        # @return [Array]
        def order_of(interval)
          from, to = interval
          [to ? 1 : 0, from ? 0 : 1, -from.to_s.delete("-").to_i, to.to_s]
        end

        # The facts of a unit that state the interval a group of names holds
        # for, and those that state no interval at all
        #
        # @param facts [Array<Relaton::Org::Unit::Name>]
        # @param interval [Array<String, nil>]
        # @return [Array]
        def matching(facts, interval)
          facts.select do |fact|
            fact.valid.nil? || [fact.valid.from, fact.valid.to] == interval
          end
        end

        # The names of a unit as one localized text, each in the language and
        # the script the record states for it
        #
        # @param names [Array<Relaton::Org::Unit::Name, Relaton::Org::Unit::Scope>]
        # @return [LocalizedText, nil]
        def text_of(names)
          strings = names.reject { |name| name.text.to_s.empty? }
            .map { |name| localized_string_of(name) }
          LocalizedText.cast(strings) if strings.any?
        end

        # One name of a record as a localized string, in the language and the
        # script the record states for it; a scope states a language and no
        # script
        #
        # @param name [Relaton::Org::Unit::Name, Relaton::Org::Unit::Scope]
        # @return [LocalizedString]
        def localized_string_of(name)
          script = name.is_a?(Relaton::Org::Unit::Name) ? name.script : nil
          LocalizedString.new(value: name.text, language: name.language,
                              script: script)
        end

        # The description of a unit: the first scope the record states, as the
        # record states no member that holds several of them
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [LocalizedText, nil]
        def description_of(unit, report)
          report.set_aside!("scope entries beyond the first",
                            unit.scope.length - 1)
          text_of(unit.scope.first(1))
        end

        # The OrganizationType of the profile a unit is written with
        #
        # @param unit [Relaton::Org::Unit]
        # @return [String]
        def type_of(unit)
          shared = unit.kind&.shared
          family = Relaton::Org::Schemes.family_of(shared)
          return DIVISION_TYPE if family == GOVERNANCE_FAMILY

          GROUP_TYPE
        end

        # What the unit is, in its body's own words and in the shared concepts
        # of the kinds scheme
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Kind, nil]
        def kind_of(unit)
          return nil unless unit.kind

          Kind.new(concept: unit.kind.concept, shared: unit.kind.shared,
                   duration: unit.kind.duration, scheme: unit.kind.scheme)
        end

        # The identifiers the body gives the unit, kept whole as the body
        # writes them
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<Identifier>]
        def identifiers_of(unit, report)
          unit.identifiers.map do |identifier|
            report.set_aside!("identifier paths", identifier.path.length)
            Identifier.new(scheme: identifier.scheme,
                           notation: identifier.notation,
                           canonical: identifier.canonical)
          end
        end

        # The statuses of the unit, each over the interval it held for
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<Status>]
        def statuses_of(unit, report)
          unit.status.map do |assignment|
            validity = validity_from(assignment.valid&.from,
                                     assignment.valid&.to, report)
            Status.new(value: assignment.status, validity: validity,
                       certainty: assignment.certainty)
          end
        end

        # The uids of the organizations the unit is a part of: the units and
        # the organizations its record states as its parents
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<String>]
        def parents_of(unit, report)
          unit.parents.flat_map do |parent|
            refs = [parent.unit&.ref, parent.organization&.ref].compact
            report.set_aside!("parents stating no uid") if refs.empty?
            refs
          end
        end

        # The provenance of the facts the record holds
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Array<Source>]
        def sources_of(unit)
          unit.sources.map do |source|
            Source.new(feed: source.feed, page: source.page, at: source.at,
                       sha256: source.sha256)
          end
        end

        # What the events of a record state in the profile, by the member that
        # states it
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def events_of(unit, report)
          facts = { successor: [], predecessor: [], dissolved_on: nil,
                    renamed_to: nil }
          unit.events.each { |event| read_event(event, facts, report) }
          facts
        end

        # Reads one event into the facts the profile states
        #
        # @param event [Relaton::Org::Unit::Event]
        # @param facts [Hash]
        # @param report [Report]
        # @return [Hash]
        def read_event(event, facts, report)
          case event.type
          when MERGER then merger_of(event, facts, report)
          when CONCLUSION then conclusion_of(event, facts, report)
          when RENAMING then renaming_of(event, facts, report)
          else report.set_aside!("#{event.type || 'untyped'} events")
          end
        end

        # The date a conclusion states the unit was dissolved on, where the
        # event states one; the profile states no dissolution without a date
        #
        # @param event [Relaton::Org::Unit::Event]
        # @param facts [Hash]
        # @param report [Report]
        # @return [String, Integer]
        def conclusion_of(event, facts, report)
          return report.set_aside!("conclusions stating no date") if
            event.date.nil?

          facts[:dissolved_on] ||= event.date
        end

        # The organizations a merger states the unit merged into and the ones
        # it merged
        #
        # @param event [Relaton::Org::Unit::Event]
        # @param facts [Hash]
        # @param report [Report]
        # @return [Array<String>]
        def merger_of(event, facts, report)
          facts[:successor].concat(refs_of(event.successors, report))
          facts[:predecessor].concat(refs_of(event.predecessors, report))
        end

        # The organization a renaming states the unit was renamed to, where the
        # event states exactly one; the names the unit had before are not uids
        # the profile can state
        #
        # @param event [Relaton::Org::Unit::Event]
        # @param facts [Hash]
        # @param report [Report]
        # @return [Array<String>, Integer]
        def renaming_of(event, facts, report)
          report.set_aside!("names a renaming leaves behind",
                            event.predecessors.length)
          successors = event.successors
          if successors.length > 1
            return report.set_aside!("renamings stating several successors")
          end

          facts[:renamed_to] = refs_of(successors, report).first
        end

        # The uids of the units a reference states, leaving out the references
        # that state none
        #
        # @param refs [Array<Relaton::Org::Unit::UnitRef>]
        # @param report [Report]
        # @return [Array<String>]
        def refs_of(refs, report)
          refs.filter_map do |ref|
            next ref.ref if ref.ref

            report.set_aside!("unit references stating no uid")
          end
        end

        # The validity of an interval of the record, where the interval states
        # a start: the profile states no validity without one
        #
        # @param from [String, nil]
        # @param to [String, nil]
        # @param report [Report]
        # @return [Validity, nil]
        def validity_from(from, to, report)
          report.set_aside!("intervals stating no start") if to && from.nil?
          Validity.new(valid_from: from, valid_to: to) if from
        end

        # Counts what a record states and the profile states no member for,
        # and what the persons wave carries
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def report_facts(unit, report)
          report.set_aside!("sdo agents") if unit.sdo
          bookkeeping = unit.generated_by || unit.schema_version
          report.set_aside!("record bookkeeping") if bookkeeping
          report.set_aside!("status periods", unit.status.count(&:period))
          report.set_aside!("sources stated per fact", fact_sources(unit))
          report_untitled(unit, report)
          report_deferred(unit, report)
        end

        # Counts the names of a record that state no text
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def report_untitled(unit, report)
          names = unit.names + unit.abbreviations + unit.scope
          report.set_aside!("names stating no text",
                            names.count { |name| name.text.to_s.empty? })
        end

        # The sources the record states per fact, which the profile states once
        # per document
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Integer]
        def fact_sources(unit)
          facts = SOURCED.flat_map { |name| unit.public_send(name) }
          facts.count(&:source) + (unit.kind&.source ? 1 : 0)
        end

        # Counts the entries of the collections the persons wave carries
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def report_deferred(unit, report)
          DEFERRED.each do |name|
            report.defer!(name.to_s, unit.public_send(name).length)
          end
          report.defer!("charters", unit.charter ? 1 : 0)
        end

        # Writes one document, and refuses a second one at its path
        #
        # @param organization [Organization]
        # @param out [String]
        # @param body [String]
        # @param key [String]
        # @param report [Report]
        # @return [String] the path written
        def write(organization, out, body, key, report)
          dir = File.join(out, body)
          path = File.join(dir, "#{key}.jsonld")
          raise Error, "#{path} is written twice" if @paths.key?(path)

          @paths[path] = true
          FileUtils.mkdir_p(dir)
          File.write(path, organization.to_json(pretty: true),
                     encoding: "UTF-8")
          report.written!(path)
        end
      end
    end
  end
end
