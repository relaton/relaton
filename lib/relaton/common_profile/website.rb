# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A website of the subject of a profile: the address of the website,
    # and a description of what the website is where one is given.
    class Website < Contact
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Website" }

      # The address of the website. An address is present in every website
      # contact.
      #
      # @return [String, nil]
      attribute :uri, :string, required: true

      # A description of the website.
      #
      # @return [LocalizedText, nil]
      attribute :description, LocalizedText

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
        map "uri", to: :uri
        map "description", to: :description
      end
    end
  end
end
