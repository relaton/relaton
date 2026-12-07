# frozen_string_literal: true

module Relaton
  module CommonProfile
    class VCard
      # One vCard: the properties the card states, in the order the card
      # states them. The card answers a property by its name whatever the
      # case the file writes it in, and leaves the reading of what a property
      # means to the converter that reads the card.
      class Record
        # One property of a vCard: its name, its parameters with the values
        # each states, its value as the card writes it, and the components of
        # that value.
        #
        # The components are the value split into the parts its structure has
        # -- the several names of an ORG, the several address components of
        # an ADR -- at the separators the value does not escape, each
        # unescaped as RFC 6350 section 3.4 states.
        Property = Struct.new(:name, :params, :value, :components,
                              keyword_init: true) do
          # The values of one parameter of the property, or an empty array
          # where the property states none
          #
          # @param key [String] the name of the parameter
          # @return [Array<String>]
          def param(key)
            params.fetch(key.upcase, [])
          end
        end

        # @return [Array<Property>]
        attr_reader :properties

        # @param properties [Array<Property>] the properties of the card
        def initialize(properties)
          @properties = properties
        end

        # The first property of a name, or nil where the card states none
        #
        # @param name [String]
        # @return [Property, nil]
        def [](name)
          properties.find { |property| property.name == name.upcase }
        end

        # The properties of a name, in the order the card states them
        #
        # @param name [String]
        # @return [Array<Property>]
        def all(name)
          properties.select { |property| property.name == name.upcase }
        end

        # The value of the first property of a name, as the card writes it
        #
        # @param name [String]
        # @return [String, nil]
        def value(name)
          self[name]&.value
        end

        # The components of the first property of a name
        #
        # @param name [String]
        # @return [Array<String>]
        def components(name)
          self[name]&.components || []
        end
      end
    end
  end
end
