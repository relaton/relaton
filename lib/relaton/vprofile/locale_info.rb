# frozen_string_literal: true

module Relaton
  module VProfile
    # The locale of a text: the language the text is written in, as a code
    # of ISO 639, the script it is written in, as a code of ISO 15924, and
    # the written-language conversion system that produced it, as a code of
    # ISO 24229, where the text is a conversion of a text written in
    # another script, as in the romanization of a name. The language and
    # the script of a locale together identify the written form of a
    # language in which the text is given.
    #
    # An embedded object of the {PersonalInformation}: the locale of each
    # language the person speaks, and the locale of each localized string
    # of the profile that states one.
    class LocaleInfo < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "LocaleInfo" }

      # The language of the text, as an ISO 639 code. A language is present
      # in every locale.
      #
      # @return [String, nil]
      attribute :language, :string, required: true

      # The script the text is written in, as an ISO 15924 code.
      #
      # @return [String, nil]
      attribute :script, :string

      # The written-language conversion system by which the text was
      # produced, as an ISO 24229 code.
      #
      # @return [String, nil]
      attribute :transliteration, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "language", to: :language
        map "script", to: :script
        map "transliteration", to: :transliteration
      end
    end
  end
end
