module Relaton
  module Astm
    # An ASTM bibliographic item. ASTM adds no element to the shared model: the
    # Crossref deposit maps onto `Bib` as it is, so the only flavor-specific
    # values are `ext/flavor` and the document class in `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
