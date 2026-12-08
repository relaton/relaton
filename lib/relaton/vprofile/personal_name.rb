# frozen_string_literal: true

module Relaton
  module VProfile
    # The name of a person, as the structured name model of the vProfile
    # programme states it. A personal name is a resource of the profile in
    # its own right: it is referred to by its identifier and is not
    # embedded in the {PersonalInformation}, which allows the same name to
    # be referred to by several resources and allows the rendering of the
    # name to be governed by the display preferences of its owner.
    #
    # A name is given either as its components or as the preformatted form
    # that the structured name model names the complete name: the string
    # the party that recorded the name wrote it as, not broken down into
    # its components. A name whose components are not known states the
    # complete name alone.
    #
    # The provenance of the name is an extension of the profile that the
    # register of relaton states with the member prefixed +relaton:+; a
    # consumer of the profile that does not know the extension ignores it.
    class PersonalName < Lutaml::Model::Serializable
      # The context IRI of the personal name document, which names the
      # class of the resource in the JSON-LD representation of the profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/personalName"

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the name within the directory, as an
      # absolute URI. An identifier is present in every personal name.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The forenames of the person, in their order in the name.
      #
      # @return [Array<String>]
      attribute :given_name, :string, collection: true, initialize_empty: true

      # The surname of the person.
      #
      # @return [String, nil]
      attribute :surname, :string

      # The generational portion of the name, such as Jr. or III.
      #
      # @return [String, nil]
      attribute :generational_name, :string

      # The honorifics that precede the name, in their order, such as Dr.
      # or Prof.
      #
      # @return [Array<String>]
      attribute :honorific, :string, collection: true, initialize_empty: true

      # The name as the party that recorded it wrote it, not broken down
      # into its components. A name states either its components or its
      # complete form, and may state both.
      #
      # @return [String, nil]
      attribute :complete_name, :string

      # The provenance of the facts the register holds, one entry per
      # reading. The member is an extension of the register, carried as
      # +relaton:sources+ in the representation.
      #
      # @return [Array<Source>]
      attribute :sources, Source, collection: true, initialize_empty: true

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "honorific", to: :honorific
        map "givenName", to: :given_name
        map "surname", to: :surname
        map "generationalName", to: :generational_name
        map "completeName", to: :complete_name
        map "relaton:sources", to: :sources
      end
    end
  end
end
