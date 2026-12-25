require_relative "../shareable"

module Relaton
  module Gb
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[standard recommendation])

      attribute :type, :string, values: TYPES
    end
  end
end
