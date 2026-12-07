# frozen_string_literal: true

module Relaton
  module CommonProfile
    # An availability of the subject of a profile through one means of
    # contact: the dates and times at which the subject is available, the
    # dates and times within them at which it is not, the time zone the
    # dates and times are understood in, and the recurrence rule that
    # generates the recurrences of the dates and times. The office hours a
    # business card states are an availability.
    class Availability < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Availability" }

      # The dates and times at which the subject is available, each a
      # representation of ISO 8601 that denotes a point in time or an
      # interval of time. At least one date and time is present in every
      # availability.
      #
      # @return [Array<String>]
      attribute :available_dates, :string, collection: (1..)

      # The dates and times within the available dates at which the subject
      # is not available, each a representation of ISO 8601. A public
      # holiday within a period of weekly office hours is an exclusion.
      #
      # @return [Array<String>]
      attribute :available_exclusions, :string, collection: true,
                                                initialize_empty: true

      # The time zone within which the available dates and the exclusions
      # are understood, as a name of the IANA Time Zone Database. Where the
      # time zone is absent, each value carries its own UTC offset.
      #
      # @return [String, nil]
      attribute :time_zone, :string

      # The recurrence rule that generates the recurrences of each value of
      # the available dates and of the exclusions, written as the value of
      # the RRULE property of RFC 5545. Where the recurrence is absent, the
      # values stand once each.
      #
      # @return [String, nil]
      attribute :recurrence, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availableDates", to: :available_dates
        map "availableExclusions", to: :available_exclusions
        map "timeZone", to: :time_zone
        map "recurrence", to: :recurrence
      end
    end
  end
end
