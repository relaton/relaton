# frozen_string_literal: true

require "fileutils"

module Relaton
  module VProfile
    module Converters
      # Writes the person documents of the organizational register of
      # relaton (relaton/org-units-data), which holds one
      # +Relaton::Org::Unit+ record per unit as one YAML file. The reader
      # needs the org namespace loaded, which the rake task does. It reads
      # the same records as {FromRegister} and carries what that reader
      # defers: the persons wave of the register.
      #
      # The persons of the register are the holders of its posts: every
      # member a record states is an organization, so no member is written
      # as a person. One {Person} document is written per distinct holder
      # of a body, one {PersonalName} document per person, one
      # {Affiliation} document per person and unit the person holds a post
      # in, and one {AffiliationRole} document per post. The identifier of
      # a person document is minted from the body and the holder's name,
      # as https://relaton.org/persons/<body>/<key>: the register states
      # no identifier for any holder, so the key is the name reduced to
      # its letters and digits, and two holders of a body whose names
      # reduce alike share one person.
      #
      # The register states no kind for an association of a holder with a
      # unit, so an affiliation states none; the organization a role
      # names is the unit the post is held in, whose document carries the
      # parents; and a role carries the title the post states. A post that
      # states no role is set aside, for the profile states no role
      # without a title; it establishes the association all the same.
      #
      # The profile states the relationship of a person to another person,
      # and the register states no relation between two persons: its
      # liaisons are associations of units and organizations, so no
      # {Relationship} document is written. The members, the liaisons, the
      # secretariats and the charter of a record are carried the way the
      # register records them, as the members of the unit document
      # prefixed +relaton:+ that the profile states no class for. The
      # relations and the contacts of a record are deferred: no wave
      # carries them yet.
      class FromRegisterPersons < FromRegister
        # The prefix of the identifier of a person document, minted from
        # the body of the register and the person's key
        PERSONS_PREFIX = "https://relaton.org/persons/"

        # What the documents the report counts are called
        SUBJECT = "documents"

        # The collections of a record this wave defers, each entry of
        # which a conversion counts; the members, posts, secretariats,
        # liaisons and charter a record states are carried
        DEFERRED = %i[relations contacts].freeze

        class << self
          #
          # Writes the person documents of one register
          #
          # @param dir [String] the root of the register
          # @param out [String] the directory to write into
          # @return [Report]
          def convert(dir, out)
            new.convert(dir, out)
          end
        end

        #
        # Writes one unit document with the collections the register
        # records, one person document and one personal name document per
        # distinct holder of a body, one affiliation document per person
        # and unit, and one role document per post
        #
        # @param dir [String] the root of the register
        # @param out [String]
        # @return [Report]
        def convert(dir, out)
          report = Report.new(SUBJECT)
          reset_state
          records_in(dir).each { |unit| convert_unit(unit, out, report) }
          @organizations.each do |ref, agent|
            convert_organization(ref, agent, out, report)
          end
          write_persons(out, report)
          report
        end

        private

        # Clears what a conversion carries, as the reader of the register
        # clears what it carries
        def reset_state
          @paths = {}
          @organizations = {}
          @persons = {}
          @affiliations = {}
        end

        # Creates the directory a document's key places it in, where the
        # key is a path of its own, as the key of a personal name document
        # or of a role document is
        #
        # @param document [Lutaml::Model::Serializable]
        # @param out [String]
        # @param body [String]
        # @param key [String]
        # @param report [Report]
        # @return [String] the path written
        def write(document, out, body, key, report)
          FileUtils.mkdir_p(File.join(out, body, File.dirname(key)))
          super
        end

        # Writes the document of one unit record with the collections the
        # record states, and the person documents its posts state
        #
        # @param unit [Relaton::Org::Unit]
        # @param out [String]
        # @param report [Report]
        # @return [Integer]
        def convert_unit(unit, out, report)
          body, key = directory_of(unit.id)
          return report.set_aside!("records stating no uid") unless body && key

          organization_of_body(body, unit.sdo)
          write(organization_of(unit, report), out, body, key, report)
          convert_posts(unit, body, key, out, report)
        end

        # Every member of the unit document a unit record states
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def attributes_of(unit, report)
          super.merge(units_of(unit, report))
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
        #   Relaton::Org::Unit::Charter, Relaton::Org::Unit::Post]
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

        # Counts the collections of a record this wave defers
        #
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash]
        def report_deferred(unit, report)
          DEFERRED.each do |name|
            report.defer!(name.to_s, unit.public_send(name).length)
          end
        end

        # Writes one role document per post of a unit, and registers the
        # association of every person the posts name with the unit
        #
        # @param unit [Relaton::Org::Unit]
        # @param body [String]
        # @param key [String]
        # @param out [String]
        # @param report [Report]
        # @return [Hash]
        def convert_posts(unit, body, key, out, report)
          unit.posts.each do |post|
            next unless (entry = person_of(post, body, key, unit, report))
            next if unstateable_post?(post, report)

            write_role(post, entry, key, out, report)
          end
        end

        # Whether a post states nothing the profile carries it by: the
        # facts it states are counted, and the association it establishes
        # stands
        #
        # @param post [Relaton::Org::Unit::Post]
        # @param report [Report]
        # @return [Boolean]
        def unstateable_post?(post, report)
          report.set_aside!("post periods") if post.period
          report.set_aside!("posts stating no role") if post.role.to_s.empty?
          post.role.to_s.empty?
        end

        # The entry of a person a post names, registered the first time
        # the person is named, with the association the post establishes
        #
        # @param post [Relaton::Org::Unit::Post]
        # @param body [String]
        # @param key [String]
        # @param unit [Relaton::Org::Unit]
        # @param report [Report]
        # @return [Hash, nil]
        def person_of(post, body, key, unit, report)
          name = post.holder&.name.to_s
          slug = slug_of(name)
          if slug.empty?
            report.set_aside!("holder names that state no key")
            return nil
          end

          person_entry_of(body, slug, name, key, unit)
        end

        # The entry of a person, registered under the identifier the body
        # and the person's key state
        #
        # @param body [String]
        # @param slug [String]
        # @param name [String]
        # @param key [String]
        # @param unit [Relaton::Org::Unit]
        # @return [Hash]
        def person_entry_of(body, slug, name, key, unit)
          uid = "#{PERSONS_PREFIX}#{body}/#{slug}"
          entry = @persons[uid] ||= { uid: uid, body: body, slug: slug,
                                      name: name.strip, sources: [],
                                      affiliations: [] }
          entry[:sources].concat(unit.sources)
          affiliation_of(entry, key, unit)
          entry
        end

        # The association of a person with a unit, registered the first
        # time a post of the unit names the person
        #
        # @param entry [Hash] the entry of the person
        # @param key [String] the key of the unit
        # @param unit [Relaton::Org::Unit]
        # @return [Hash]
        def affiliation_of(entry, key, unit)
          uid = "#{entry[:uid]}/affiliation/#{key}"
          @affiliations[uid] ||= { uid: uid, entry: entry, key: key,
                                   unit: unit.id, sources: sources_of(unit),
                                   refs: [] }
          entry[:affiliations] << uid unless entry[:affiliations].include?(uid)
          @affiliations[uid]
        end

        # The association a role document is written from, as the posts of
        # the person's record registered it
        #
        # @param entry [Hash] the entry of the person
        # @param key [String] the key of the unit
        # @return [Hash]
        def affiliation_for(entry, key)
          @affiliations.fetch("#{entry[:uid]}/affiliation/#{key}")
        end

        # The key of a person a name reduces to: the name in its letters
        # and digits, lower-cased, in their order, with every run of the
        # characters between them one hyphen
        #
        # @param name [String]
        # @return [String]
        def slug_of(name)
          name.strip.downcase.gsub(/[^\p{L}\p{N}]+/, "-")
            .gsub(/\A-+|-+\z/, "")
        end

        # Writes the role document of one post, and names the role on the
        # association it is held in
        #
        # @param post [Relaton::Org::Unit::Post]
        # @param entry [Hash] the entry of the person that holds the post
        # @param key [String] the key of the unit the post is held in
        # @param out [String]
        # @param report [Report]
        # @return [String] the path written
        def write_role(post, entry, key, out, report)
          affiliation = affiliation_for(entry, key)
          slug = role_slug_of(post.role, affiliation)
          role = role_document(post, affiliation, slug, report)
          affiliation[:refs] << role.uid
          write(role, out, entry[:body],
                "#{entry[:slug]}/affiliation/#{key}/#{slug}", report)
        end

        # The role document of one post, over the term the post runs for,
        # in the unit the association is held in
        #
        # @param post [Relaton::Org::Unit::Post]
        # @param affiliation [Hash] the association the role is held in
        # @param slug [String] the key of the role within the affiliation
        # @param report [Report]
        # @return [AffiliationRole]
        def role_document(post, affiliation, slug, report)
          AffiliationRole.new(
            uid: "#{affiliation[:uid]}/#{slug}",
            title: LocalizedText.cast(post.role),
            organizations: [affiliation[:unit]],
            validity: validity_from(post.term&.from, post.term&.to, report),
            sources: affiliation[:sources],
          )
        end

        # The key of a role a post states, unique within the affiliation:
        # a role whose key is taken already is numbered afresh
        #
        # @param role [String]
        # @param affiliation [Hash] the association the role is held in
        # @return [String]
        def role_slug_of(role, affiliation)
          taken = affiliation[:refs].map { |uid| uid.rpartition("/").last }
          next_role_slug(slug_of(role), taken)
        end

        # The first key of a base that the keys taken leave free
        #
        # @param base [String]
        # @param taken [Array<String>]
        # @return [String]
        def next_role_slug(base, taken)
          candidates = [base] + (2..(taken.length + 1)).map do |number|
            "#{base}-#{number}"
          end
          (candidates - taken).first
        end

        # Writes the affiliation document of every association the posts
        # of the register state, the associations in identifier order
        #
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        def write_affiliations(out, report)
          @affiliations.keys.sort.map do |uid|
            write_affiliation(@affiliations[uid], out, report)
          end
        end

        # Writes the affiliation document of one association
        #
        # @param affiliation [Hash] the association
        # @param out [String]
        # @param report [Report]
        # @return [String] the path written
        def write_affiliation(affiliation, out, report)
          entry = affiliation[:entry]
          document = Affiliation.new(uid: affiliation[:uid],
                                     roles: affiliation[:refs],
                                     sources: affiliation[:sources])
          write(document, out, entry[:body],
                "#{entry[:slug]}/affiliation/#{affiliation[:key]}", report)
        end

        # Writes the affiliation document of every association the posts
        # of the register state, then the person document and the personal
        # name document of every person, each in identifier order
        #
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        def write_persons(out, report)
          write_affiliations(out, report)
          @persons.keys.sort.map do |uid|
            write_person(@persons[uid], out, report)
          end
        end

        # Writes the person document and the personal name document of
        # one person
        #
        # @param entry [Hash] the entry of the person
        # @param out [String]
        # @param report [Report]
        # @return [Array<String>]
        def write_person(entry, out, report)
          sources = dedup_sources(entry[:sources])
          write(Person.new(uid: entry[:uid], name: "#{entry[:uid]}/name",
                           affiliations: entry[:affiliations].sort,
                           sources: sources),
                out, entry[:body], entry[:slug], report)
          write_name(entry, sources, out, report)
        end

        # Writes the personal name document of one person
        #
        # @param entry [Hash] the entry of the person
        # @param sources [Array<Source>] the readings the person's facts
        #   rest on
        # @param out [String]
        # @param report [Report]
        # @return [String] the path written
        def write_name(entry, sources, out, report)
          write(PersonalName.new(uid: "#{entry[:uid]}/name",
                                 complete_name: entry[:name],
                                 sources: sources),
                out, entry[:body], "#{entry[:slug]}/name", report)
        end

        # The readings a person's facts rest on, each once: the readings
        # of every record that names the person
        #
        # @param stated [Array<Relaton::Org::Unit::Source>]
        # @return [Array<Source>]
        def dedup_sources(stated)
          stated.uniq do |source|
            [source.feed, source.page, source.at, source.sha256]
          end.map do |source|
            Source.new(feed: source.feed, page: source.page, at: source.at,
                       sha256: source.sha256)
          end
        end
      end
    end
  end
end
