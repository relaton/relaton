# frozen_string_literal: true

module Relaton
  module CommonProfile
    # One text of a {LocalizedText} in one locale: the text itself, together
    # with the language it is written in, as a code of ISO 639, and the
    # script it is written in, as a code of ISO 15924. A text whose locale
    # is the default locale of the directory that holds the profile carries
    # neither attribute.
    class LocalizedString < Lutaml::Model::Serializable
      # The text, as a String. The text is present in every localized
      # string of the profile.
      #
      # @return [String, nil]
      attribute :value, :string, required: true

      # The language of the text, as an ISO 639 code.
      #
      # @return [String, nil]
      attribute :language, :string

      # The script the text is written in, as an ISO 15924 code.
      #
      # @return [String, nil]
      attribute :script, :string

      key_value do
        map "@value", to: :value
        map "@language", to: :language
        map "@script", to: :script
      end
    end
  end
end
