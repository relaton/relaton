module Relaton
  module Ashrae
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
