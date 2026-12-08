# frozen_string_literal: true

module Relaton
  module VProfile
    # A personal profile: the resource whose subject is a person. The
    # person carries the personal information of the person, the means of
    # contacting the person that hold irrespective of any affiliation
    # role, and the identifiers of the affiliation, relationship,
    # qualification and publication resources of the person, which are
    # resources of the profile in their own right.
    #
    # The identifier of the person identifies the resource of the
    # directory and not the human being whom the resource represents: a
    # directory that holds two resources for one human being has no means
    # in this model of stating that the two resources represent the same
    # human being.
    #
    # The provenance of the facts the register holds is an extension of
    # the profile that the register of relaton states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know
    # the extension ignores it.
    class Person < Lutaml::Model::Serializable
      # The context IRI of the personal profile document, which names the
      # class of the resource in the JSON-LD representation of the
      # profile. The context is named personalProfile, after the personal
      # profile that it represents.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/personalProfile"

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the person within the directory, as an
      # absolute URI. An identifier is present in every person.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The identifier of the {PersonalName} of the person, which is a
      # document of its own.
      #
      # @return [String, nil]
      attribute :name, :string

      # The personal information of the person.
      #
      # @return [PersonalInformation, nil]
      attribute :personal_information, PersonalInformation

      # The means of contacting the person, in their order of preference.
      # These are the means of contact that hold irrespective of any
      # affiliation role of the person; those of a position are carried by
      # the {AffiliationRole}.
      #
      # @return [Array<Contact>]
      attribute :contacts, Contact, collection: true, initialize_empty: true,
                                    polymorphic: [Email, PhoneNumber,
                                                  PresenceMessaging,
                                                  LocatingAddress, Website]

      # The identifiers of the affiliations of the person, one for each
      # association of the person with organizations.
      #
      # @return [Array<String>]
      attribute :affiliations, :string, collection: true,
                                        initialize_empty: true

      # The identifiers of the relationships of the person to other
      # persons.
      #
      # @return [Array<String>]
      attribute :relationships, :string, collection: true,
                                         initialize_empty: true

      # The identifiers of the qualifications that have been granted to the
      # person.
      #
      # @return [Array<String>]
      attribute :qualifications, :string, collection: true,
                                          initialize_empty: true

      # The identifiers of the bibliographic items of the publications of
      # which the person is a contributor.
      #
      # @return [Array<String>]
      attribute :publications, :string, collection: true,
                                        initialize_empty: true

      # The keywords that categorize the person.
      #
      # @return [Array<LocalizedTextList>]
      attribute :keywords, LocalizedTextList, collection: true,
                                              initialize_empty: true

      # The notes on the person, in the order in which they are to be read.
      #
      # @return [Array<LocalizedTextList>]
      attribute :notes, LocalizedTextList, collection: true,
                                           initialize_empty: true

      # The public keys of the person.
      #
      # @return [Array<PublicKey>]
      attribute :public_keys, PublicKey, collection: true,
                                         initialize_empty: true

      # The provenance of the facts the register holds, one entry per
      # reading. The member is an extension of the register, carried as
      # +relaton:sources+ in the representation.
      #
      # @return [Array<Source>]
      attribute :sources, Source, collection: true, initialize_empty: true

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "name", to: :name
        map "personalInformation", to: :personal_information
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
        map "affiliations", to: :affiliations
        map "relationships", to: :relationships
        map "qualifications", to: :qualifications
        map "publications", to: :publications
        map "keywords", to: :keywords
        map "notes", to: :notes
        map "publicKeys", to: :public_keys
        map "relaton:sources", to: :sources
      end
    end
  end
end
