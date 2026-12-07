# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A telephone number of the subject of a profile, as a tel URI, as
    # specified in RFC 3966, together with the country whose numbering plan
    # the number belongs to, as an ISO 3166 code. The country is stated in
    # addition to the number because a tel URI in global form carries the
    # country code of the number without naming the country, and a tel URI
    # in national form carries no country at all.
    class PhoneNumber < Contact
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "PhoneNumber" }

      # The country whose numbering plan the telephone number belongs to,
      # as an ISO 3166 code.
      #
      # @return [String, nil]
      attribute :country, :string

      # The telephone number, as a tel URI. A number is present in every
      # telephone contact.
      #
      # @return [String, nil]
      attribute :number, :string, required: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
        map "country", to: :country
        map "number", to: :number
      end
    end
  end
end
