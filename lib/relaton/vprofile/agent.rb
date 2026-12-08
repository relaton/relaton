# frozen_string_literal: true

module Relaton
  module VProfile
    # An organization or a person a record of the organizational register
    # of relaton names: a member of a unit, the holder of a post, the
    # organization that holds the secretariat of a unit. Referred to by
    # its own identifier where the register states one, and by its name
    # and its abbreviation where it does not.
    #
    # The class is an extension of the profile that the register states
    # within the members prefixed +relaton:+; a consumer of the profile
    # that does not know the extension ignores it.
    class Agent < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the extension writes it.
      attribute :embedded_type, :string, default: -> { "Agent" }

      # The identifier of the agent, as an absolute URI.
      #
      # @return [String, nil]
      attribute :ref, :string

      # The name the record names the agent by.
      #
      # @return [String, nil]
      attribute :name, :string

      # The abbreviation the record names the agent by.
      #
      # @return [String, nil]
      attribute :abbreviation, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "ref", to: :ref
        map "name", to: :name
        map "abbreviation", to: :abbreviation
      end
    end
  end
end
