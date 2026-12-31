# frozen_string_literal: true

require "yaml"
require_relative "type/role_type"

module Relaton
  module Bib
    class Contributor < Lutaml::Model::Serializable
      class Role < Lutaml::Model::Serializable
        # The document functions and contributor roles a bibliographic item
        # carries, as the shared vocabulary states them
        # (lib/relaton/org/schemes/functions.yaml). The file is read once:
        # the role type validates against the data, never a copy of it.
        FUNCTIONS_PATH =
          Relaton::Shareable.deep_freeze(File.expand_path("../../org/schemes/functions.yaml", __dir__))
        FUNCTIONS = YAML.safe_load(
          File.read(FUNCTIONS_PATH, encoding: "UTF-8"),
        ).fetch("values").keys.freeze

        attribute :type, RoleType,
                  values: FUNCTIONS,
                  transform: {
                    import: ->(value) { RoleType::ALIASES.fetch(value, value) },
                  }
        attribute :description, LocalizedMarkedUpString,
                  collection: true, initialize_empty: true

        xml do
          root "role"
          map_attribute "type", to: :type
          map_element "description", to: :description
        end
      end

      attribute :role, Role, collection: true, initialize_empty: true
      # person/organization are declared here directly rather than imported
      # from ContributionInfo: in ContributionInfo they are a choice, and
      # importing a choice's attributes/mappings raises "Attribute 'person'
      # not found in Relaton::Bib::Contributor" under some lutaml-model
      # builds (relaton/relaton#996). The attributes and the XML mapping are
      # the same; the BIPM brochure contributor shape (role + person)
      # validates and serializes as before.
      attribute :person, Person
      attribute :organization, Organization

      xml do
        root "contributor"

        map_element "role", to: :role
        map_element "person", to: :person
        map_element "organization", to: :organization
      end
    end
  end
end
