# frozen_string_literal: true

require "lutaml/model"

module Relaton
  # The data model of the Common Profile (CalConnect CC/WD 36031:2026, the
  # vCard 4.0 successor): the personal and organizational information of a
  # directory of profiles, represented as resources that refer to one
  # another by their identifiers. This namespace holds the organizational
  # side of the model -- the {Organization} resource, the
  # {OrganizationalInformation} it carries per period of its presentation,
  # and the {Contact}, {LocalizedText} and other embedded classes those use.
  #
  # The reference serialization of the model is the JSON-LD representation
  # of the profile's clause 16: each resource is a JSON-LD document whose
  # @context names the class of the resource, whose @id carries its uid, and
  # whose embedded objects carry an @type that names their class. The
  # representation of every class is declared with lutaml-model key_value
  # mappings, so a document round-trips through the framework's own
  # +to_json+ and +from_json+.
  #
  #   org = Relaton::CommonProfile::Organization.from_json(document)
  #   org.validate!
  #   org.to_json
  #
  # The readers that write a document out of what a standards body or the
  # organizational register of relaton publishes are the {Converters}, and the
  # reader of the vCard files the SDOs publish is the {VCard}.
  module CommonProfile
    # The error the model's own rules raise: a constraint of the profile
    # that no attribute-level check expresses, such as the geographic
    # location that states at least one of its two attributes.
    class Error < StandardError; end

    autoload :LocalizedString, "relaton/common_profile/localized_string"
    autoload :LocalizedText, "relaton/common_profile/localized_text"
    autoload :Validity, "relaton/common_profile/validity"
    autoload :MemorableDate, "relaton/common_profile/memorable_date"
    autoload :Availability, "relaton/common_profile/availability"
    autoload :Image, "relaton/common_profile/image"
    autoload :GeographicLocation, "relaton/common_profile/geographic_location"
    autoload :Contact, "relaton/common_profile/contact"
    autoload :Email, "relaton/common_profile/email"
    autoload :PhoneNumber, "relaton/common_profile/phone_number"
    autoload :PresenceMessaging, "relaton/common_profile/presence_messaging"
    autoload :LocatingAddress, "relaton/common_profile/locating_address"
    autoload :Website, "relaton/common_profile/website"
    autoload :Status, "relaton/common_profile/status"
    autoload :Source, "relaton/common_profile/source"
    autoload :Identifier, "relaton/common_profile/identifier"
    autoload :Kind, "relaton/common_profile/kind"
    autoload :VCard, "relaton/common_profile/vcard"
    autoload :Converters, "relaton/common_profile/converters"
    autoload :Manifest, "relaton/common_profile/manifest"
    autoload :OrganizationalInformation,
             "relaton/common_profile/organizational_information"
    autoload :Organization, "relaton/common_profile/organization"
  end
end
