module Relaton
  module Csa
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
