module Relaton
  module Api
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
