require_relative "../../shareable"

module Relaton
  module Iec
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[
        international-standard technical-specification technical-report publicly-available-specification
        international-workshop-agreement guide industry-technical-agreement system-reference-deliverable
      ])

      attribute :content, :string, values: TYPES
    end
  end
end
