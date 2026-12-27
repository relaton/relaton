module Relaton
  module Aia
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
