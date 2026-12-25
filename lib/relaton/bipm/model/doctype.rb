require_relative "../../shareable"

module Relaton
  module Bipm
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[
        brochure mise-en-pratique rapport monographie guide meeting-report
        technical-report working-party-note strategy cipm-mra resolution policy
      ])

      attribute :content, :string, values: TYPES
    end
  end
end
