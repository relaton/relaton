module Relaton
  module AsdStan
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
