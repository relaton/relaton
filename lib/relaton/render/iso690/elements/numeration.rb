# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Numeration and pagination (ISO 690:2021 clause 7.9), under the
        # slot name the first packs used. The element is Extent: the
        # volume and issue in the resource's own terms, then the page
        # range of the part cited.
        class Numeration < Extent
        end
      end
    end
  end
end
