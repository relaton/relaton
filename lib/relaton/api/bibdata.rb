module Relaton
  module Api
    class Bibdata < Item
      model ItemData
      include Bib::BibdataShared
    end
  end
end
