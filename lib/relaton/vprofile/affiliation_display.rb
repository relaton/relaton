# frozen_string_literal: true

module Relaton
  module VProfile
    # The rendering of one {Affiliation} for one context. A profile holds
    # one set of resources, and its subject is represented by it in
    # several contexts: a person who holds a position in a group of a
    # division of an institute is known to the visitors of the institute
    # by the institute, to the colleagues of the division by the division
    # and the institute, and to the members of the group by all three.
    # The display states which of the organizations named by the roles of
    # the affiliation a rendering of the affiliation names; the several
    # representations of the person are each a display over the same
    # resources.
    #
    # The party that maintains the profile decides which display, if any,
    # is served to which consumer. A consumer that renders an affiliation
    # role without a display names the organizations of the role in their
    # order.
    class AffiliationDisplay < Lutaml::Model::Serializable
      # The context IRI of the affiliation display document, which names
      # the class of the resource in the JSON-LD representation of the
      # profile.
      CONTEXT =
        "https://vprofile.org/jsonld/profile/affiliationDisplay"

      # The @context member of the document, bound to {CONTEXT}.
      attribute :context, :string, default: -> { CONTEXT }

      # The unique identifier of the display within the directory, as an
      # absolute URI. An identifier is present in every affiliation
      # display.
      #
      # @return [String, nil]
      attribute :uid, :string, required: true

      # The identifier of the affiliation the display is defined for. An
      # affiliation is present in every affiliation display.
      #
      # @return [String, nil]
      attribute :affiliation, :string, required: true

      # The identifiers of the organizations that the display names,
      # ordered from the most specific organization to the most general,
      # as the organizations of an affiliation role are. Every value is an
      # organization that is named by an affiliation role of the
      # affiliation.
      #
      # @return [Array<String>]
      attribute :organizations, :string, collection: true,
                                         initialize_empty: true

      key_value do
        map "@context", to: :context, render_default: true
        map "@id", to: :uid
        map "affiliation", to: :affiliation
        map "organizations", to: :organizations
      end
    end
  end
end
