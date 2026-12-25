# frozen_string_literal: true

require_relative "../shareable"

module Relaton
  module VProfile
    # An organization: the counterparty of an affiliation role, and the
    # subject of an organizational profile. The organization is a resource
    # of the profile: it has an identifier of its own, and it is recorded
    # once and referred to by everything that is affiliated with it, so
    # that a change of the name of an organization is made in one place.
    #
    # The organization states the information it presents itself with, one
    # entry per period of its presentation, with the entry that applies at
    # present first; the organizations it is a part of, where an
    # organization that several organizations establish jointly states each
    # of them and no parent is the primary one; the means of contacting it
    # at present; and its memorable dates.
    #
    # The members whose representation carries the prefix +relaton:+ are an
    # extension of the profile that the organizational register of relaton
    # states: the identifiers the body gives the organization, what the
    # organization is, the statuses it had over time, the organizations that
    # succeed and precede it, the date it was dissolved on, the organization
    # it was renamed to, and the provenance of the facts the register holds.
    # A consumer of the profile that does not know the extension ignores
    # these members.
    class Organization < Lutaml::Model::Serializable
      # The context IRI of the organization document, which names the class
      # of the resource in the JSON-LD representation of the profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/organization"

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the organization within the directory, as
      # an absolute URI. The identifier remains stable for the lifetime of
      # the organization and is never reused for another organization. An
      # identifier is present in every organization.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The information the organization presents itself with, one entry
      # per period of its presentation, in the reverse order of time: the
      # information that applies at present is the first value.
      #
      # @return [Array<OrganizationalInformation>]
      attribute :information, OrganizationalInformation, collection: true,
                                                         initialize_empty: true

      # The organizations the organization is a part of, as the institute of
      # which a division is a part. Each value is the uid of the parent
      # organization, which is the form the representation states a parent
      # with; an organization that several organizations establish jointly,
      # such as ISO/IEC JTC 1, states each of them, and no parent is the
      # primary one.
      #
      # @return [Array<String>]
      attribute :parent, :string, collection: true, initialize_empty: true

      # The means of contacting the organization at present, in their order
      # of preference. The means of contact of a period before are carried
      # by the information entry of that period.
      #
      # @return [Array<Contact>]
      attribute :contacts, Contact, collection: true, initialize_empty: true,
                                    polymorphic: [Email, PhoneNumber,
                                                  PresenceMessaging,
                                                  LocatingAddress, Website]

      # The memorable dates of the organization, such as the date of its
      # foundation.
      #
      # @return [Array<MemorableDate>]
      attribute :memorable_dates, MemorableDate, collection: true,
                                                 initialize_empty: true

      # The identifiers the body gives the organization, in the schemes the
      # body identifies its units by. The member is an extension of the
      # register, carried as +relaton:identifiers+ in the representation.
      #
      # @return [Array<Identifier>]
      attribute :identifiers, Identifier, collection: true,
                                          initialize_empty: true

      # What the organization is, in its own body's words and in the shared
      # concepts of the kinds scheme. The member is an extension of the
      # register, carried as +relaton:kind+ in the representation.
      #
      # @return [Kind, nil]
      attribute :kind, Kind

      # The statuses of the organization, each over the interval it held
      # for. The member is an extension of the register, carried as
      # +relaton:status+ in the representation.
      #
      # @return [Array<Status>]
      attribute :status, Status, collection: true, initialize_empty: true

      # The uids of the organizations that succeed the organization. The
      # member is an extension of the register, carried as
      # +relaton:successor+ in the representation.
      #
      # @return [Array<String>]
      attribute :successor, :string, collection: true, initialize_empty: true

      # The uids of the organizations that precede the organization. The
      # member is an extension of the register, carried as
      # +relaton:predecessor+ in the representation.
      #
      # @return [Array<String>]
      attribute :predecessor, :string, collection: true,
                                       initialize_empty: true

      # The date the organization was dissolved on, where it was. The
      # member is an extension of the register, carried as
      # +relaton:dissolvedOn+ in the representation.
      #
      # @return [String, nil]
      attribute :dissolved_on, :string

      # The uid of the organization the organization was renamed to, where
      # it was. The member is an extension of the register, carried as
      # +relaton:renamedTo+ in the representation.
      #
      # @return [String, nil]
      attribute :renamed_to, :string

      # The provenance of the facts the register holds, one entry per
      # reading. The member is an extension of the register, carried as
      # +relaton:sources+ in the representation.
      #
      # @return [Array<Source>]
      attribute :sources, Source, collection: true, initialize_empty: true

      # The organizations that are members of the unit, each with the role
      # the member holds. The member is an extension of the register,
      # carried as +relaton:members+ in the representation, and is stated
      # by the reader that carries the collections of a unit record.
      #
      # @return [Array<Membership>]
      attribute :members, Membership, collection: true,
                                      initialize_empty: true

      # The liaisons the unit holds to other units and to organizations.
      # The member is an extension of the register, carried as
      # +relaton:liaisons+ in the representation, and is stated by the
      # reader that carries the collections of a unit record.
      #
      # @return [Array<Liaison>]
      attribute :liaisons, Liaison, collection: true, initialize_empty: true

      # The organization that holds the secretariat of the unit. The
      # member is an extension of the register, carried as
      # +relaton:secretariats+ in the representation, and is stated by the
      # reader that carries the collections of a unit record.
      #
      # @return [Array<Secretariat>]
      attribute :secretariats, Secretariat, collection: true,
                                            initialize_empty: true

      # The charter the unit works under. The member is an extension of
      # the register, carried as +relaton:charter+ in the representation,
      # and is stated by the reader that carries the collections of a
      # unit record.
      #
      # @return [Charter, nil]
      attribute :charter, Charter

      # The class of each contact, named by the @type the JSON-LD
      # representation of the profile writes a contact with
      CONTACT_TYPES = Relaton::Shareable.deep_freeze({
        attribute: "@type",
        class_map: {
          "Email" => "Relaton::VProfile::Email",
          "PhoneNumber" => "Relaton::VProfile::PhoneNumber",
          "PresenceMessaging" => "Relaton::VProfile::PresenceMessaging",
          "LocatingAddress" => "Relaton::VProfile::LocatingAddress",
          "Website" => "Relaton::VProfile::Website",
        },
      })

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "information", to: :information
        map "parentOrganization", to: :parent
        map "contacts", to: :contacts, polymorphic: CONTACT_TYPES
        map "memorableDates", to: :memorable_dates
        map "relaton:identifiers", to: :identifiers
        map "relaton:kind", to: :kind
        map "relaton:status", to: :status
        map "relaton:successor", to: :successor
        map "relaton:predecessor", to: :predecessor
        map "relaton:dissolvedOn", to: :dissolved_on
        map "relaton:renamedTo", to: :renamed_to
        map "relaton:sources", to: :sources
        map "relaton:members", to: :members
        map "relaton:liaisons", to: :liaisons
        map "relaton:secretariats", to: :secretariats
        map "relaton:charter", to: :charter
      end
    end
  end
end
