module Relaton
  module Aami
    class Bibitem < Item
      model ItemData
      include Bib::BibitemShared
    end
  end
end
