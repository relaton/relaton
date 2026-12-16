module Relaton
  module Bsh
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
