module Relaton
  module Csa
    # A CSA Group bibliographic item. CSA adds no element to the shared model: a
    # record maps onto `Bib` as it is, so the only flavor-specific values are
    # `ext/flavor` and the document class in `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
