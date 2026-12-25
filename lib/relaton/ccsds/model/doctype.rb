require_relative "../../shareable"

module Relaton
  module Ccsds
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[standard practice report specification record])

      attribute :content, :string, values: TYPES
    end
  end
end
