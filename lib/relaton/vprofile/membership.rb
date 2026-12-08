# frozen_string_literal: true

module Relaton
  module VProfile
    # A member of a unit of the organizational register of relaton, with
    # the role the member holds in the unit. The members of a unit are
    # organizations: the bodies that take part in the work of the unit,
    # such as the member associations of a committee or the member states
    # of a commission. The entry is an extension of the profile's
    # Organization that the register states with the member prefixed
    # +relaton:+; a consumer of the profile that does not know the
    # extension ignores it.
    class Membership < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Membership" }

      # The member of the unit. A member is present in every membership.
      #
      # @return [Agent, nil]
      attribute :member, Agent, required: true

      # The role the member holds in the unit.
      #
      # @return [String, nil]
      attribute :role, :string

      # The period the membership runs for. Where the validity is absent,
      # the membership holds at present.
      #
      # @return [Validity, nil]
      attribute :validity, Validity

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "member", to: :member
        map "role", to: :role
        map "validity", to: :validity
      end
    end
  end
end
