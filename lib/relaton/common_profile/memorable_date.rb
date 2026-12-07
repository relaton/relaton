# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A memorable date of the subject of a profile, such as the date of the
    # foundation of an organization: the date and time that is
    # commemorated, and a description of what it commemorates.
    class MemorableDate < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "MemorableDate" }

      # The date and time that is commemorated, as a representation of ISO
      # 8601. A date is present in every memorable date.
      #
      # @return [String, nil]
      attribute :date, :string, required: true

      # A description of what the date commemorates.
      #
      # @return [LocalizedText, nil]
      attribute :description, LocalizedText

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "date", to: :date
        map "description", to: :description
      end
    end
  end
end
