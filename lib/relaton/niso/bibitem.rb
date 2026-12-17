module Relaton
  module Niso
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
