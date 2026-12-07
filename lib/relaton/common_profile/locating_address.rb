# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A locating address of the subject of a profile: it states where the
    # subject can be located. The address itself is a digital address that
    # conforms to an address profile of ISO 19160-6, whose components the
    # address models of that standard keep with their structure intact, so
    # that an address entered in one country renders in the format of
    # another country without loss. The model carries the address as the
    # representation ISO 19160-6 states it in, as a string.
    class LocatingAddress < Contact
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "LocatingAddress" }

      # The identifier of the address profile the address conforms to, as a
      # URI. An identifier is present in every locating address.
      #
      # @return [String, nil]
      attribute :profile_id, :string, required: true

      # The address, as the digital address that conforms to the address
      # profile the profileId identifies, in the representation ISO
      # 19160-6 states it in. An address is present in every locating
      # address.
      #
      # @return [String, nil]
      attribute :address, :string, required: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
        map "profileId", to: :profile_id
        map "address", to: :address
      end
    end
  end
end
