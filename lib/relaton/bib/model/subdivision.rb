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
      # The formatted presentation of the subdivision's identifier
      # (relaton/relaton#1022): metanorma presentation XML prints the rendered
      # form beside each `<identifier>` (`<fmt-identifier><tt><semx …>TC
      # 34</semx></tt></fmt-identifier>`). The raw element keeps its markup so
      # it round-trips, and declaring the row is what lets the leptris XML
      # plan of Subdivision (and the Bibdata chain it sits in) accept the
      # presentation XML instead of falling back on `:complement_unknown_children`
      # under lutaml 0.12.84's derived plans.
      attribute :fmt_identifier, :string, collection: true, initialize_empty: true

      xml do
        root "subdivision"
        map_attribute "type", to: :type
        map_attribute "subtype", to: :subtype
        map_element "unitRef", to: :unit_ref
        map_element "fmt-identifier", to: :fmt_identifier, raw: :element
      end
    end
  end
end
