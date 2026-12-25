require_relative "../shareable"

module Relaton
  module Jis
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[japanese-industrial-standard technical-report technical-specification amendment])

      attribute :type, :string, values: TYPES
    end
  end
end
