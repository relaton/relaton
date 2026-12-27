module Relaton
  module Aia
    # An AIA bibliographic item. AIA adds no element to the shared model: a
    # mailing row maps onto `Bib` as it is, so the only flavor-specific values
    # are `ext/flavor` and the document class in `ext/doctype`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
