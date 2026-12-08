# frozen_string_literal: true

module Relaton
  module VProfile
    # The relation between the subject of a personal profile and another
    # person. A resource of the {Person}: it states the relation from the
    # subject to the other person, and the other person is referred to by
    # the identifier of the person that represents that person, whether
    # the directory that holds that person is the directory that holds the
    # subject or another directory.
    #
    # The kind states the relation of the other person to the subject: the
    # value parent states that the other person is a parent of the
    # subject. The reciprocal of a relationship is stated by the person
    # that represents the other person, and a directory does not infer it.
    class Relationship < Lutaml::Model::Serializable
      # The context IRI of the relationship document, which names the
      # class of the resource in the JSON-LD representation of the
      # profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/relationship"

      # The values of the RelationshipType enumeration of the profile,
      # which state the relation of the other person to the subject.
      KINDS = %w[
        parent child sibling spouse partner relative guardian ward
        colleague manager subordinate assistant contact co-resident friend
        other
      ].freeze

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the relationship within the directory, as
      # an absolute URI. An identifier is present in every relationship.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The kind of the relation: one of the values of the
      # RelationshipType enumeration of the profile. A kind is present in
      # every relationship.
      #
      # @return [String, nil]
      attribute :kind, :string, values: KINDS, required: true

      # The other person, as the identifier of the person that represents
      # that person. An other person is present in every relationship.
      #
      # @return [String, nil]
      attribute :other, :string, required: true

      # A description of the relation.
      #
      # @return [LocalizedText, nil]
      attribute :description, LocalizedText

      # The period during which the relation holds. A relation that has
      # ended is removed from the profile by an end date where the law
      # that applies to the directory requires its retention.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "kind", to: :kind
        map "other", to: :other
        map "description", to: :description
        map "validity", to: :validity
      end
    end
  end
end
