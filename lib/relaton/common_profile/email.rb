# frozen_string_literal: true

module Relaton
  module CommonProfile
    # An email address of the subject of a profile, as a mailto URI, as
    # specified in RFC 6068.
    class Email < Contact
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Email" }

      # The email address, as a mailto URI. An address is present in every
      # email contact.
      #
      # @return [String, nil]
      attribute :email, :string, required: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
        map "email", to: :email
      end
    end
  end
end
