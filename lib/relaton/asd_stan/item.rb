module Relaton
  module AsdStan
    # An ASD-STAN bibliographic item. ASD-STAN adds no element to the shared
    # model: a listing page's entry maps onto `Bib` as it is, so the only
    # flavor-specific values are `ext/flavor` and the document class in
    # `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
