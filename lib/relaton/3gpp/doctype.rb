require_relative "../shareable"

module Relaton
  module ThreeGpp
    class Doctype < Relaton::Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[TR TS])

      attribute :content, :string, values: TYPES
    end
  end
end
