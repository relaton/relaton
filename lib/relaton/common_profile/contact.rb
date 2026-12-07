# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A means by which a person or an organization can be reached. The
    # Contact class is abstract: every contact of the profile is an
    # instance of one of its specializations -- {Email}, {PhoneNumber},
    # {PresenceMessaging}, {LocatingAddress} and {Website} -- and the class
    # of a contact is stated by the @type member of its representation.
    #
    # Where several contacts of one kind are carried by a resource, the
    # order of the values is the order of preference of the owner of the
    # profile, and the first value is the preferred one. Every contact may
    # carry the availabilities of the subject through it.
    class Contact < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming the class of the
      # contact, as the JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "Contact" }

      # The availabilities of the subject through the contact. Where
      # several availabilities are carried, the subject is available at the
      # union of the dates and times that they state.
      #
      # @return [Array<Availability>]
      attribute :availability, Availability, collection: true,
                                             initialize_empty: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "availability", to: :availability
      end

      # Initializes the contact. The Contact class is abstract, so a direct
      # construction of it is an error: a contact is constructed as one of
      # the specializations the class names, and a construction of a
      # specialization reaches the constructor of the model.
      #
      # @param attributes [Hash] the attributes of the specialization
      # @raise [NotImplementedError] on a direct construction of the base
      def initialize(*)
        if instance_of?(Contact)
          raise NotImplementedError,
                "Contact is abstract; construct an Email, PhoneNumber, " \
                "PresenceMessaging, LocatingAddress or Website instead"
        end

        super
      end
    end
  end
end
