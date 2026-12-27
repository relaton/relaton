module Relaton
  module Csa
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
