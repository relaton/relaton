module Relaton
  module Bib
    class Subdivision < Lutaml::Model::Serializable
      include OrganizationType

      attribute :type, :string
      attribute :subtype, :string
      # The unit record the subdivision is, where the document states it
      # (relaton/relaton#680): the identifier the body gives the unit, in its
      # scheme, and the date the unit is meant where the reference is dated.
      # The type is the org record model's own, so a document and the
      # register state one shape.
      attribute :unit_ref, Relaton::Org::Unit::UnitRef

      xml do
        root "subdivision"
        map_attribute "type", to: :type
        map_attribute "subtype", to: :subtype
        map_element "unitRef", to: :unit_ref
      end
    end
  end
end
