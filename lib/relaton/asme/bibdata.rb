module Relaton
  module Asme
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
