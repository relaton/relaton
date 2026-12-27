module Relaton
  module Amca
    # An AMCA bibliographic item. AMCA adds no element to the shared model: a
    # document page maps onto `Bib` as it is, so the only flavor-specific
    # values are `ext/flavor` and the document class in `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
