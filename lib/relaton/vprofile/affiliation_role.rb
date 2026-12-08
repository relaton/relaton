# frozen_string_literal: true

module Relaton
  module VProfile
    # The position that a person holds within an {Affiliation}. A resource
    # of its own, so that it can be addressed separately from the person
    # and from the organization. It is composed of its validity, its
    # memorable dates and its contacts, which have no existence apart from
    # the role, and it refers to the organizations in which the position
    # is held, which exist independently of it.
    #
    # A person who holds several positions in one organization holds
    # several roles in one affiliation. A position that the person no
    # longer holds is retained with a validity whose validTo states when
    # the role ended.
    #
    # The provenance of the facts the register holds is an extension of
    # the profile that the register of relaton states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know
    # the extension ignores it.
    class AffiliationRole < Lutaml::Model::Serializable
      # The context IRI of the affiliation role document, which names the
      # class of the resource in the JSON-LD representation of the
      # profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/affiliationRole"

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the role within the directory, as an
      # absolute URI. An identifier is present in every affiliation role.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The title of the position, such as Computer Scientist or
      # Professor. A title is present in every affiliation role.
      #
      # @return [LocalizedText, nil]
      attribute :title, LocalizedText, required: true

      # The organizational unit in which the position is held, where the
      # unit is not recorded as an organization of its own.
      #
      # @return [LocalizedText, nil]
      attribute :department, LocalizedText

      # The identifiers of the organizations in which the position is
      # held, ordered from the most specific organization to the most
      # general, as the group, the division and the institute in which a
      # position is held. Each value after the first is the parent of the
      # value before it, and the sequence may end before the root of the
      # hierarchy is reached.
      #
      # @return [Array<String>]
      attribute :organizations, :string, collection: true,
                                         initialize_empty: true

      # The period during which the person holds the role. Where the
      # validity is absent, no period is stated for the role.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      # The memorable dates of the role, such as the date of appointment.
      #
      # @return [Array<MemorableDate>]
      attribute :memorable_dates, MemorableDate, collection: true,
                                                 initialize_empty: true

      # The means of contacting the person in the role, in their order of
      # preference. The telephone number, the mailbox and the office
      # address of a position are carried here and not on the person.
      #
      # @return [Array<Contact>]
      attribute :contacts, Contact, collection: true, initialize_empty: true,
                                    polymorphic: [Email, PhoneNumber,
                                                  PresenceMessaging,
                                                  LocatingAddress, Website]

      # The provenance of the facts the register holds, one entry per
      # reading. The member is an extension of the register, carried as
      # +relaton:sources+ in the representation.
      #
      # @return [Array<Source>]
      attribute :sources, Source, collection: true, initialize_empty: true

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "title", to: :title
        map "department", to: :department
        map "organizations", to: :organizations
        map "validity", to: :validity
        map "memorableDates", to: :memorable_dates
        map "contacts", to: :contacts, polymorphic: {
          attribute: "@type",
          class_map: {
            "Email" => "Relaton::VProfile::Email",
            "PhoneNumber" => "Relaton::VProfile::PhoneNumber",
            "PresenceMessaging" => "Relaton::VProfile::PresenceMessaging",
            "LocatingAddress" => "Relaton::VProfile::LocatingAddress",
            "Website" => "Relaton::VProfile::Website",
          },
        }
        map "relaton:sources", to: :sources
      end
    end
  end
end
