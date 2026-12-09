# frozen_string_literal: true

require "fileutils"

module Relaton
  module VProfile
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
      # The posts, relations and contacts of a record are deferred.
      class FromRegister
        # The family of the kinds scheme whose concepts are divisions of their
        # body rather than groups that do its work
        # The prefix of the identifier of a body of the register, which is
        # the identifier its units' records state for their parent and the
        # identifier of the document of the body the vCards write
        ORGANIZATION_PREFIX = "https://relaton.org/orgs/"

        GOVERNANCE_FAMILY = "governance"

        # The OrganizationType of the profile a unit is written with
        GROUP_TYPE = "group"
        DIVISION_TYPE = "division"

        # The event types of the register the profile states a member for
        MERGER = "merger"
        CONCLUSION = "conclusion"
        RENAMING = "renaming"

        # The collections of a record the members the document does not carry
        # carry as members of their own
        DEFERRED = %i[posts relations contacts].freeze

        # The directory of a register that holds what a body was read as,
        # which holds no unit record
        READINGS = "readings"

        # The collections of a record whose entries state a source of their
        # own; the profile states the provenance once per document, so every
        # reading they cite is named on the document
        SOURCED = %i[names abbreviations identifiers scope status events
                     parents members posts secretariats liaisons relations
                     contacts].freeze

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
          @organizations = {}
          records_in(dir).each { |unit| convert_unit(unit, out, report) }
          @organizations.each do |ref, agent|
            convert_organization(ref, agent, out, report)
          end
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

          organization_of_body(body, unit.sdo)
          write(organization_of(unit, report), out, body, key, report)
        end

        # Notes the agent a record states for the body its uid places it
        # under, as the agent of that body's document
        #
        # @param body [String]
        # @param agent [Relaton::Org::Unit::Agent, nil]
        # @return [Hash]
        def organization_of_body(body, agent)
          @organizations[ORGANIZATION_PREFIX + body] ||= agent
        end

        # Writes the document of a body of the register from the agent its
        # records state -- the name, the abbreviation and the address the
        # body is reached at -- where no document of the body is on disk: a
        # document written from what the body publishes of itself is richer,
        # and stands
        #
        # @param body [String]
        # @param agent [Relaton::Org::Unit::Agent]
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        # Writes the document of an organization the records name as a
        # parent, from the agent they state -- the name, the abbreviation and
        # the address the organization is reached at -- where no document of
        # the organization is on disk: a document written from what the
        # organization publishes of itself is richer, and stands
        #
        # @param ref [String] the identifier of the organization
        # @param agent [Relaton::Org::Unit::Agent]
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        def convert_organization(ref, agent, out, report)
          body = ref.delete_prefix(ORGANIZATION_PREFIX)
          return if agent.nil? || File.exist?(File.join(out, body,
                                                        "main.jsonld"))

          write(organization_stated_by(agent, ref), out, body, "main", report)
        end

        # The organization document of an organization the records name as a
        # parent, from the agent they state
        #
        # @param ref [String] the identifier of the organization
        # @param agent [Relaton::Org::Unit::Agent]
        # @return [Organization]
        def organization_stated_by(agent, ref)
          Organization.new(
            uid: ref,
            information: [OrganizationalInformation.new(
              name: LocalizedText.cast(stated_name_of(agent)),
              abbreviation: LocalizedText.cast(agent.abbreviation.to_s),
              type: "standards-body",
              contacts: [Website.new(uri: agent.ref)].compact,
            )],
          )
        end

        # The name a record states for an organization it names as a parent:
        # its name, or its abbreviation where the record states no other, for
        # a record that names an organization by its abbreviation alone names
        # it by that abbreviation
        #
        # @param agent [Relaton::Org::Unit::Agent]
        # @return [String]
        def stated_name_of(agent)
          agent.name.to_s.empty? ? agent.abbreviation.to_s : agent.name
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
          }.merge(units_of(unit, report)).merge(events_of(unit, report))
        end

        # The collections of a record the profile states no class for,
        # carried the way the register records them
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def units_of(unit, report)
          { members: memberships_of(unit, report),
            liaisons: liaisons_of(unit, report),
            secretariats: secretariats_of(unit, report),
            charter: charter_of(unit, report) }
        end

        # The members of a unit, with the role each holds
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<Membership>]
        def memberships_of(unit, report)
          unit.members.filter_map do |membership|
            member = membership_of(membership, report)
            next unless member

            Membership.new(member: member, role: membership.role,
                           validity: interval_of(membership, report))
          end
        end

        # The member of one membership, where the record names one
        #
        # @param membership [Relaton::Org::Unit::Membership]
        # @param report [Report]
        # @return [Agent, nil]
        def membership_of(membership, report)
          agent = agent_of(membership.member)
          report.set_aside!("memberships naming no member") unless agent
          report.set_aside!("membership periods") if agent &&
            membership.period
          agent
        end

        # The liaisons a unit holds, with the type each is classed as
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<Liaison>]
        def liaisons_of(unit, report)
          unit.liaisons.filter_map do |liaison|
            target = liaison_target_of(liaison, report)
            next unless target

            Liaison.new(target: target, type: liaison.type,
                        validity: interval_of(liaison, report))
          end
        end

        # The target of one liaison, where the record names one
        #
        # @param liaison [Relaton::Org::Unit::Liaison]
        # @param report [Report]
        # @return [UnitRef, nil]
        def liaison_target_of(liaison, report)
          target = ref_of(liaison.target)
          report.set_aside!("liaisons naming no target") unless target
          target
        end

        # The organizations that hold the secretariat of a unit
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<Secretariat>]
        def secretariats_of(unit, report)
          unit.secretariats.filter_map do |secretariat|
            organization = secretariat_holder_of(secretariat, report)
            next unless organization

            Secretariat.new(organization: organization,
                            validity: interval_of(secretariat, report))
          end
        end

        # The organization that holds one secretariat, where the record
        # names one
        #
        # @param secretariat [Relaton::Org::Unit::Secretariat]
        # @param report [Report]
        # @return [Agent, nil]
        def secretariat_holder_of(secretariat, report)
          agent = agent_of(secretariat.organization)
          unless agent
            report.set_aside!("secretariats naming no organization")
          end
          agent
        end

        # The charter a unit works under
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Charter, nil]
        def charter_of(unit, report)
          return nil unless unit.charter

          Charter.new(document: document_of(unit.charter.document),
                      validity: interval_of(unit.charter, report))
        end

        # The interval a fact of the record holds for, as the profile
        # states it: the profile states no validity without a start
        #
        # @param fact [Relaton::Org::Unit::Membership,
        #   Relaton::Org::Unit::Liaison, Relaton::Org::Unit::Secretariat,
        #   Relaton::Org::Unit::Charter]
        # @param report [Report]
        # @return [Validity, nil]
        def interval_of(fact, report)
          validity_from(fact.valid&.from, fact.valid&.to, report)
        end

        # An agent of the register as the extension states it
        #
        # @param agent [Relaton::Org::Unit::Agent, nil]
        # @return [Agent, nil]
        def agent_of(agent)
          return nil unless agent

          Agent.new(ref: agent.ref, name: agent.name,
                    abbreviation: agent.abbreviation)
        end

        # A unit a liaison names, as the extension states it
        #
        # @param target [Relaton::Org::Unit::UnitRef, nil]
        # @return [UnitRef, nil]
        def ref_of(target)
          return nil unless target

          UnitRef.new(ref: target.ref, scheme: target.scheme,
                      notation: target.notation, at: target.at)
        end

        # A document a charter cites, as the extension states it
        #
        # @param document [Relaton::Org::Unit::DocumentRef, nil]
        # @return [DocumentRef, nil]
        def document_of(document)
          return nil unless document

          DocumentRef.new(ref: document.ref, identifier: document.identifier)
        end

        # The information entries of a unit, one per interval its names hold
        # for, the entry that applies at present first
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Array<OrganizationalInformation>]
        def information_of(unit, report)
          groups = name_groups(unit)
          return [reference_entry(unit, report)] if groups.empty?

          description = description_of(unit, report)
          groups.map do |interval, names|
            information_entry(unit, names, interval, description, report)
          end
        end

        # The information entry of a unit the body names by its reference
        # alone, as the committees a body lists by reference and no title: the
        # canonical notation is the name, and the entry applies at present
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [OrganizationalInformation]
        def reference_entry(unit, report)
          notation = unit.identifiers.find(&:canonical)&.notation ||
            unit.identifiers.first&.notation
          unless notation
            raise Error, "#{unit.id} states neither a name nor an identifier"
          end

          OrganizationalInformation.new(
            name: LocalizedText.cast(notation), type: type_of(unit),
            description: description_of(unit, report)
          )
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
          refs = unit.parents.flat_map do |parent|
            parent_refs_of(parent, report)
          end
          return refs unless refs.empty?

          # A record that states no parent is a unit of the body its uid
          # places it under, and the body is its parent
          body, = directory_of(unit.id)
          [ORGANIZATION_PREFIX + body]
        end

        # The identifiers a parentage states: the unit it names or the
        # organization it names, never both
        #
        # @param parent [Relaton::Org::Unit::Parentage]
        # @param report [Report]
        # @return [Array<String>]
        def parent_refs_of(parent, report)
          organization_stated(parent.organization)
          stated = [parent.unit&.ref, parent.organization&.ref].compact
          report.set_aside!("parents stating no uid") if stated.empty?
          stated
        end

        # Notes the agent a record states for an organization it names as a
        # parent, as the agent of that organization's document
        #
        # @param agent [Relaton::Org::Unit::Agent, nil]
        # @return [Hash]
        def organization_stated(agent)
          return unless agent&.ref&.start_with?(ORGANIZATION_PREFIX)

          @organizations[agent.ref] ||= agent
        end

        # The sources of the document: every reading any fact of the record
        # cites, the record's own sources and the sources stated per fact
        # alike, each once. The profile states the provenance once per
        # document, so a fact's own reading is named on the document and not
        # on the fact.
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Array<Source>]
        def sources_of(unit)
          stated_sources_of(unit).uniq do |source|
            [source.feed, source.page, source.at, source.sha256]
          end.map do |source|
            Source.new(feed: source.feed, page: source.page, at: source.at,
                       sha256: source.sha256)
          end
        end

        # The record's own sources and the source every fact of it states
        #
        # @param unit [Relaton::Org::Unit]
        # @return [Array<Relaton::Org::Unit::Source>]
        def stated_sources_of(unit)
          per_fact = SOURCED.flat_map do |name|
            unit.public_send(name).map(&:source)
          end
          (unit.sources + per_fact).compact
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
          path = File.join(out, body, "#{key}.jsonld")
          raise Error, "#{path} is written twice" if @paths.key?(path)

          @paths[path] = true
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, organization.to_json(pretty: true),
                     encoding: "UTF-8")
          report.written!(path)
        end
      end
    end
  end
end
