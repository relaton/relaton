module Relaton
  module Nema
    # A NEMA bibliographic item. NEMA adds no element to the shared model:
    # the NEMA store record maps onto `Bib` as it is, so the only
    # flavor-specific value is `ext/flavor`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
