# frozen_string_literal: true

module Relaton
  module VProfile
    # The association of a person with one or more organizations,
    # comprising the affiliation roles that the person holds in the
    # association. A resource of the {Person}: it is referred to by its
    # identifier, and each of its {AffiliationRole} is a resource of its
    # own, so that a role can be addressed separately from the person and
    # from the organization.
    #
    # The affiliation carries the description of the association. Every
    # fact that depends on the position held is carried by an
    # affiliation role, in accordance with the separation of the person,
    # the role and the organization.
    #
    # The provenance of the facts the register holds is an extension of
    # the profile that the register of relaton states with the member
    # prefixed +relaton:+; a consumer of the profile that does not know
    # the extension ignores it.
    class Affiliation < Lutaml::Model::Serializable
      # The context IRI of the affiliation document, which names the class
      # of the resource in the JSON-LD representation of the profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/affiliation"

      # The values of the AffiliationKind enumeration of the profile,
      # which state the kind of an association of a person with
      # organizations.
      KINDS = %w[employment contract education membership volunteering
                 other].freeze

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the affiliation within the directory, as
      # an absolute URI. An identifier is present in every affiliation.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The kind of the association: one of the values of the
      # AffiliationKind enumeration of the profile.
      #
      # @return [String, nil]
      attribute :kind, :string, values: KINDS

      # A description of the association.
      #
      # @return [LocalizedText, nil]
      attribute :description, LocalizedText

      # The identifiers of the affiliation roles the person holds in the
      # association.
      #
      # @return [Array<String>]
      attribute :roles, :string, collection: true, initialize_empty: true

      # The provenance of the facts the register holds, one entry per
      # reading. The member is an extension of the register, carried as
      # +relaton:sources+ in the representation.
      #
      # @return [Array<Source>]
      attribute :sources, Source, collection: true, initialize_empty: true

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "kind", to: :kind
        map "description", to: :description
        map "roles", to: :roles
        map "relaton:sources", to: :sources
      end
    end
  end
end
