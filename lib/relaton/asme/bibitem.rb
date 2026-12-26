module Relaton
  module Asme
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
