# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A text of the profile given in one or more locales: the
    # InternationalizedString of the Common Profile. A localized text
    # carries one or more {LocalizedString} entries, one for each locale in
    # which the text is given, in the order of preference of the party that
    # maintains the profile; the first entry is the preferred one. At least
    # one entry is present in every localized text.
    #
    # The class is a lutaml-model value type rather than a model class, so
    # that a localized text is represented as a single value of every
    # attribute that carries one. Its representation follows clause 16 of
    # the profile: the value of a localized text is a JSON string where the
    # text is given in one locale whose language and script are not stated,
    # and an array of embedded localized-string objects -- each with its
    # @value and, where stated, its @language and @script -- otherwise. The
    # +cast+, +from_json+ and +to_json+ overrides are the lutaml-model
    # extension points for exactly this per-format shaping of a value type.
    class LocalizedText < Lutaml::Model::Type::Value
      # The localized strings of the text, one for each locale in which the
      # text is given, in their order of preference.
      #
      # @return [Array<LocalizedString>]
      def strings
        value.is_a?(::Array) ? value : []
      end

      # The text in its preferred locale, which is the text a consumer that
      # matches no locale of its own presents.
      #
      # @return [String]
      def to_s
        strings.first&.value.to_s
      end

      # Whether the text carries at least one localized string and every
      # string it carries states its text.
      #
      # @return [Boolean]
      def valid?
        strings.any? && strings.all?(&:value)
      end

      # Reads a value of any form clause 16 gives localized text -- a JSON
      # string, an embedded localized-string object, an array of either, or
      # a localized text -- and returns the text it states, or +nil+ where
      # the value states no text.
      #
      # @param value [String, Hash, Array, LocalizedText, nil]
      # @return [LocalizedText, nil]
      def self.cast(value, _options = {})
        return nil if value.nil?
        return value if value.is_a?(self)
        return nil if value.is_a?(::Array) && value.empty?

        new(value)
      end

      # Reads the JSON form of a localized text, as the lutaml-model
      # deserialization entry point of a value type does.
      #
      # @param value [String, Hash, Array, nil]
      # @return [LocalizedText, nil]
      def self.from_json(value)
        cast(value)
      end

      # Writes the JSON form clause 16 gives the text: a JSON string where
      # the text is given in one locale whose language and script are not
      # stated, an embedded localized-string object where the text is given
      # in one locale whose language or script is stated, and an array of
      # embedded localized-string objects where the text is given in
      # several locales.
      #
      # @return [String, Hash, Array<Hash>, nil]
      def to_json(*_args)
        entries = strings.map(&:to_hash)
        return nil if entries.empty?

        if entries.length == 1
          return entries.first["@value"] if entries.first["@language"].nil? &&
            entries.first["@script"].nil?

          return entries.first
        end

        entries
      end

      private

      # Initializes the text from a value of any form +cast+ reads, so a
      # text constructed from a value and a text rewrapped by the
      # serialization carry the same strings. The constructor of the value
      # base is not called: it would cast the value a second time, and the
      # cast of a normalized text is the text itself, which would nest it
      # inside its own strings.
      #
      # @param value [String, Hash, Array, LocalizedText, nil]
      def initialize(value = nil) # rubocop:disable Lint/MissingSuper
        value = value.strings if value.is_a?(self.class)
        @value = normalize(value)
      end

      # Normalizes a value of any accepted form into the localized strings
      # of the text.
      #
      # @param value [String, Hash, Array, LocalizedString, nil]
      # @return [Array<LocalizedString>]
      def normalize(value)
        case value
        when ::String then [LocalizedString.new(value: value)]
        when ::Hash then [LocalizedString.from_hash(value)]
        when ::Array then value.map { |entry| read_entry(entry) }
        when LocalizedString then [value]
        else []
        end
      end

      # Reads one entry of an array form: a localized string as it is, a
      # localized-string object as its class reads it, and a bare text as a
      # string of the default locale.
      #
      # @param entry [LocalizedString, Hash, String]
      # @return [LocalizedString]
      def read_entry(entry)
        case entry
        when LocalizedString then entry
        when ::Hash then LocalizedString.from_hash(entry)
        else LocalizedString.new(value: entry.to_s)
        end
      end
    end
  end
end
