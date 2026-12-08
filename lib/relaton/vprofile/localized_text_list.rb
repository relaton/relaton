# frozen_string_literal: true

require "json"

module Relaton
  module VProfile
    # The value of a member of the profile that carries a localized text
    # several times over -- the pronouns, the keywords and the notes of a
    # person, each an InternationalizedString repeated by the member. One
    # entry of such a member is one {LocalizedText}: the entry is a JSON
    # string where the text is given in one locale whose language and
    # script are not stated, and an embedded localized-string object
    # otherwise, as clause 16 of the profile writes the value of a
    # localized text inside an array.
    #
    # The class is a lutaml-model value type of its own, apart from the
    # {LocalizedText} the members that carry one localized text use: the
    # entry of a repeated member is written as the JSON value it states,
    # in the form the JSON encoder of the framework splices into the
    # array the member carries, and the entry of a member that carries one
    # localized text is written as the value itself. The two forms are the
    # lutaml-model shaping of a value type on the two sides of its use,
    # and the class carries the form of the repeated member.
    class LocalizedTextList < Lutaml::Model::Type::Value
      # The localized texts of the entry, one for each locale in which the
      # text is given.
      #
      # @return [Array<LocalizedText>]
      attr_reader :texts

      # Reads a value of any form the member gives a localized text in --
      # a JSON string, an embedded localized-string object, an array of
      # either, or an entry -- and returns the entry it states, or +nil+
      # where the value states no text.
      #
      # @param value [String, Hash, Array, LocalizedTextList, nil]
      # @return [LocalizedTextList, nil]
      def self.cast(value, _options = {})
        return nil if value.nil?
        return value if value.is_a?(self)
        return nil if value.is_a?(::Array) && value.empty?

        new(value)
      end

      # Reads the JSON form of an entry, as the lutaml-model
      # deserialization entry point of a value type does.
      #
      # @param value [String, Hash, Array, nil]
      # @return [LocalizedTextList, nil]
      def self.from_json(value)
        cast(value)
      end

      # The text in its preferred locale, which is the text a consumer
      # that matches no locale of its own presents.
      #
      # @return [String]
      def to_s
        texts.first.to_s
      end

      # Writes the JSON value the member carries the entry with, as the
      # clause-16 value of the localized text the entry states: a JSON
      # string where the text is given in one locale whose language and
      # script are not stated, an embedded localized-string object where
      # one locale is stated, and an array of embedded localized-string
      # objects where the text is given in several locales.
      #
      # @return [String, nil] the JSON of the entry, or +nil+ where the
      #   entry states no text
      def to_json(*_args)
        values = texts.filter_map(&:to_json)
        return nil if values.empty?

        ::JSON.generate(values.length == 1 ? values.first : values)
      end

      private

      # Initializes the entry from a value of any form +cast+ reads, so
      # an entry constructed from a value and an entry rewrapped by the
      # serialization carry the same texts.
      #
      # @param value [String, Hash, Array, LocalizedText, LocalizedString,
      #   LocalizedTextList, nil]
      def initialize(value = []) # rubocop:disable Lint/MissingSuper
        entries = value.is_a?(::Hash) ? [value] : Array(value)
        @texts = entries.filter_map do |entry|
          case entry
          when LocalizedTextList then entry.texts
          when LocalizedText then entry
          else LocalizedText.cast(entry)
          end
        end.flatten
      end
    end
  end
end
