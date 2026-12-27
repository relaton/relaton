module Relaton
  module Aia
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
