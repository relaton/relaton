module Relaton
  module Bsh
    class Item < Bib::Item
      model ItemData

      attribute :ext, Ext
      attribute :docidentifier, Docidentifier, collection: true, initialize_empty: true
    end
  end
end
