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
      import_model_attributes ContributionInfo

      xml do
        root "contributor"

        map_element "role", to: :role
        import_model_mappings ContributionInfo
      end
    end
  end
end
