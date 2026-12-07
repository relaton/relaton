# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A place stated by its geographic position and its time zone. An
    # organization identifies a place by its address and states a
    # geographic location in addition. At least one of the geographic
    # position and the time zone is stated.
    class GeographicLocation < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "GeographicLocation" }

      # The geographic position of the place, as a geo URI, as specified in
      # RFC 5870.
      #
      # @return [String, nil]
      attribute :geo, :string

      # The time zone of the place, as a name of the IANA Time Zone
      # Database.
      #
      # @return [String, nil]
      attribute :time_zone, :string

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "geo", to: :geo
        map "timeZone", to: :time_zone
      end

      # The validation errors of the location, over the errors of the
      # attributes: the location is invalid where it states neither its
      # geographic position nor its time zone, which clause 6 of the
      # profile forbids.
      #
      # @param register [Symbol, nil] the lutaml-model register of the run
      # @return [Array<StandardError>]
      def collect_validation_errors(register)
        errors = super
        return errors if geo || time_zone

        errors << Error.new(
          "a geographic location states at least one of geo and timeZone",
        )
        errors
      end
    end
  end
end
