module Relaton
  module Bsh
    # BSH bibliographic item extension. Adds the BSH catalogue fields on top
    # of the shared Relaton::Bib::Ext so they round-trip through YAML and XML.
    class Ext < Bib::Ext
      attribute :format, :string
      attribute :price, :string
      attribute :completed_with, :string
      attribute :publisher_ref, :string
      attribute :note, :string

      xml do
        map_element "format", to: :format
        map_element "price", to: :price
        map_element "completed_with", to: :completed_with
        map_element "publisher_ref", to: :publisher_ref
        map_element "note", to: :note
      end

      key_value do
        map_element "format", to: :format
        map_element "price", to: :price
        map_element "completed_with", to: :completed_with
        map_element "publisher_ref", to: :publisher_ref
        map_element "note", to: :note
      end
    end
  end
end
