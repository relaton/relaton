# frozen_string_literal: true

module Relaton
  module CommonProfile
    # The identifying information of an organization for one period in
    # which the organization presented itself differently: the names it was
    # known by, the kind it is, its logos, the place it is located at, the
    # means of contacting it during the period, and the period itself. An
    # organizational information is an embedded object of the
    # {Organization}: it has no identity apart from the organization that
    # carries it.
    #
    # An organization that changes its name, its logo, its address or its
    # means of contact keeps the information it presented before the
    # change: the information that applies from the change on is a new
    # entry of the organization's information, and the entry it replaces
    # keeps a validTo at the change.
    class OrganizationalInformation < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string,
                default: -> { "OrganizationalInformation" }

      # The name by which the organization is known in the period. A name
      # is present in every organizational information.
      #
      # @return [LocalizedText, nil]
      attribute :name, LocalizedText, required: true

      # The registered legal name of the organization, where it differs
      # from the name.
      #
      # @return [LocalizedText, nil]
      attribute :legal_name, LocalizedText

      # The abbreviation by which the organization is known, such as NIST.
      # The representation states the abbreviation with the member
      # +abbrevName+, as clause 16 of the profile does.
      #
      # @return [LocalizedText, nil]
      attribute :abbreviation, LocalizedText

      # A description of the organization.
      #
      # @return [LocalizedText, nil]
      attribute :description, LocalizedText

      # The kind of the organization: one of the values of the
      # OrganizationType enumeration of the profile.
      #
      # @return [String, nil]
      attribute :type, :string,
                values: %w[
                  company
                  government
                  intergovernmental-organization
                  non-governmental-organization
                  not-for-profit
                  university
                  research-institute
                  standards-body
                  division
                  group
                  other
                ]

      # The logos of the organization, in the order of preference of the
      # organization; the first logo is the preferred one.
      #
      # @return [Array<Image>]
      attribute :logo, Image, collection: true, initialize_empty: true

      # The place at which the organization is located.
      #
      # @return [GeographicLocation, nil]
      attribute :location, GeographicLocation

      # The means of contacting the organization during the period, in
      # their order of preference.
      #
      # @return [Array<Contact>]
      attribute :contacts, Contact, collection: true, initialize_empty: true,
                                    polymorphic: [Email, PhoneNumber,
                                                  PresenceMessaging,
                                                  LocatingAddress, Website]

      # The period the information applies in. Where the validity is
      # absent, the information applies at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "name", to: :name
        map "legalName", to: :legal_name
        map "abbrevName", to: :abbreviation
        map "description", to: :description
        map "type", to: :type
        map "logo", to: :logo
        map "location", to: :location
        map "contacts", to: :contacts, polymorphic: {
          attribute: "@type",
          class_map: {
            "Email" => "Relaton::CommonProfile::Email",
            "PhoneNumber" => "Relaton::CommonProfile::PhoneNumber",
            "PresenceMessaging" => "Relaton::CommonProfile::PresenceMessaging",
            "LocatingAddress" => "Relaton::CommonProfile::LocatingAddress",
            "Website" => "Relaton::CommonProfile::Website",
          },
        }
        map "validity", to: :validity
      end
    end
  end
end
