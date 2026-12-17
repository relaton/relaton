module Relaton
  module Niso
    # A NISO bibliographic item. NISO adds no element to the shared model:
    # the Crossref record maps onto `Bib` as it is, so the only
    # flavor-specific value is `ext/flavor`.
    class Item < Bib::Item
      model ItemData
    end
  end
end
