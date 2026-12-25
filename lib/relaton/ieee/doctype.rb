require_relative "../shareable"

module Relaton
  module Ieee
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[guide recommended-practice standard whitepaper redline other])

      attribute :type, :string, values: TYPES
    end
  end
end
