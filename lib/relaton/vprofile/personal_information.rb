# frozen_string_literal: true

module Relaton
  module VProfile
    # The personal information of a person: the information that pertains
    # to that person and to no other. An embedded object of the {Person}:
    # it has no identity apart from the person that carries it.
    #
    # The name of the person is not carried here: the name is a
    # {PersonalName} resource of its own, which the person refers to by
    # its identifier. The gender, the pronouns, the biography, the
    # languages the person speaks, the interests, the photographs, the
    # location and the memorable dates are personal data whose disclosure
    # is subject to the consent of the person in many jurisdictions; they
    # are held apart from the means of contact, so that a directory is
    # able to serve the means of contact of a person without serving the
    # personal information of the person.
    class PersonalInformation < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string,
                default: -> { "PersonalInformation" }

      # The gender of the person: one of the values of the Gender
      # enumeration of the profile. A sex that is not known and a sex that
      # is not applicable are stated by the absence of the attribute.
      #
      # @return [String, nil]
      attribute :gender, :string, values: %w[male female other]

      # The pronouns by which the person asks to be addressed, such as
      # he/him or they/them, in the order of preference of the person; the
      # first value is the preferred one.
      #
      # @return [Array<LocalizedTextList>]
      attribute :pronouns, LocalizedTextList, collection: true,
                                              initialize_empty: true

      # A biography of the person.
      #
      # @return [LocalizedText, nil]
      attribute :biography, LocalizedText

      # The languages the person speaks, one entry per language, each in
      # the order of proficiency of the person, the most proficient
      # language first.
      #
      # @return [Array<LocaleInfo>]
      attribute :spoken_languages, LocaleInfo, collection: true,
                                               initialize_empty: true

      # The personal interests of the person, each as the question that
      # names the interest and the answer that states it.
      #
      # @return [Array<QuestionAndAnswer>]
      attribute :interests, QuestionAndAnswer, collection: true,
                                               initialize_empty: true

      # The photographs of the person, in the order of preference of the
      # person; the first value is the preferred photograph.
      #
      # @return [Array<Image>]
      attribute :photos, Image, collection: true, initialize_empty: true

      # The place at which the person is located. The place at which the
      # person can be reached is stated by a locating address among the
      # contacts; the location states the place as a position and a time
      # zone.
      #
      # @return [GeographicLocation, nil]
      attribute :location, GeographicLocation

      # The memorable dates of the person, such as the date of birth.
      #
      # @return [Array<MemorableDate>]
      attribute :memorable_dates, MemorableDate, collection: true,
                                                 initialize_empty: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "gender", to: :gender
        map "pronouns", to: :pronouns
        map "biography", to: :biography
        map "spokenLanguages", to: :spoken_languages
        map "interests", to: :interests
        map "photos", to: :photos
        map "location", to: :location
        map "memorableDates", to: :memorable_dates
      end
    end
  end
end
