# frozen_string_literal: true

require "lutaml/model"

module Relaton
  # The data model of the vProfile (CalConnect CC/WD 36031:2026, the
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
  #   org = Relaton::VProfile::Organization.from_json(document)
  #   org.validate!
  #   org.to_json
  #
  # The readers that write a document out of what a standards body or the
  # organizational register of relaton publishes are the {Converters}, and the
  # reader of the vCard files the SDOs publish is the {VCard}.
  module VProfile
    # The error the model's own rules raise: a constraint of the profile
    # that no attribute-level check expresses, such as the geographic
    # location that states at least one of its two attributes.
    class Error < StandardError; end

    autoload :LocalizedString, "relaton/vprofile/localized_string"
    autoload :LocalizedText, "relaton/vprofile/localized_text"
    autoload :LocalizedTextList, "relaton/vprofile/localized_text_list"
    autoload :Validity, "relaton/vprofile/validity"
    autoload :MemorableDate, "relaton/vprofile/memorable_date"
    autoload :Availability, "relaton/vprofile/availability"
    autoload :Image, "relaton/vprofile/image"
    autoload :GeographicLocation, "relaton/vprofile/geographic_location"
    autoload :Contact, "relaton/vprofile/contact"
    autoload :Email, "relaton/vprofile/email"
    autoload :PhoneNumber, "relaton/vprofile/phone_number"
    autoload :PresenceMessaging, "relaton/vprofile/presence_messaging"
    autoload :LocatingAddress, "relaton/vprofile/locating_address"
    autoload :Website, "relaton/vprofile/website"
    autoload :Status, "relaton/vprofile/status"
    autoload :Source, "relaton/vprofile/source"
    autoload :Identifier, "relaton/vprofile/identifier"
    autoload :Kind, "relaton/vprofile/kind"
    autoload :Agent, "relaton/vprofile/agent"
    autoload :UnitRef, "relaton/vprofile/unit_ref"
    autoload :DocumentRef, "relaton/vprofile/document_ref"
    autoload :Membership, "relaton/vprofile/membership"
    autoload :Liaison, "relaton/vprofile/liaison"
    autoload :Secretariat, "relaton/vprofile/secretariat"
    autoload :Charter, "relaton/vprofile/charter"
    autoload :VCard, "relaton/vprofile/vcard"
    autoload :Converters, "relaton/vprofile/converters"
    autoload :Manifest, "relaton/vprofile/manifest"
    autoload :OrganizationalInformation,
             "relaton/vprofile/organizational_information"
    autoload :Organization, "relaton/vprofile/organization"
    autoload :LocaleInfo, "relaton/vprofile/locale_info"
    autoload :QuestionAndAnswer, "relaton/vprofile/question_and_answer"
    autoload :PublicKey, "relaton/vprofile/public_key"
    autoload :PersonalName, "relaton/vprofile/personal_name"
    autoload :PersonalInformation,
             "relaton/vprofile/personal_information"
    autoload :Person, "relaton/vprofile/person"
    autoload :Affiliation, "relaton/vprofile/affiliation"
    autoload :AffiliationRole, "relaton/vprofile/affiliation_role"
    autoload :Relationship, "relaton/vprofile/relationship"
    autoload :AffiliationDisplay, "relaton/vprofile/affiliation_display"
    autoload :Validator, "relaton/vprofile/validator"
    autoload :Site, "relaton/vprofile/site"
  end
end
