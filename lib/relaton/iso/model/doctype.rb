require_relative "../../shareable"

module Relaton
  module Iso
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[
        international-standard technical-specification technical-report publicly-available-specification
        international-workshop-agreement guide recommendation amendment technical-corrigendum directive
        committee-document addendum supplement extract
      ])

      attribute :content, :string, values: TYPES
    end
  end
end
