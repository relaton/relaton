module Relaton
  module Niso
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
