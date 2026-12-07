# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A presence messaging address of the subject of a profile: the
    # address at which the subject receives instant messages, and the
    # messaging system or the protocol the address is valid for.
    class PresenceMessaging < Contact
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "PresenceMessaging" }

      # The address at which the subject receives instant messages. An
      # address is present in every presence messaging contact.
      #
      # @return [String, nil]
      attribute :uri, :string, required: true

      # The messaging system or the protocol the address is valid for, such
      # as xmpp.
      #
      # @return [String, nil]
      attribute :type, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
        map "uri", to: :uri
        map "type", to: :type
      end
    end
  end
end
