require_relative "../../shareable"

module Relaton
  module Itu
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[
        recommendation recommendation-supplement recommendation-amendment recommendation-corrigendum
        recommendation-errata recommendation-annex focus-group implementers-guide technical-paper
        technical-report joint-itu-iso-iec resolution service-publication handbook question contribution
      ])

      attribute :content, :string, values: TYPES
    end
  end
end
