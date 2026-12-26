module Relaton
  module Asme
    # An ASME bibliographic item. ASME adds no element to the shared model: the
    # catalogue record maps onto `Bib` as it is, so the only flavor-specific
    # values are `ext/flavor` and the document class in `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
