require_relative "../shareable"

module Relaton
  module Iho
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[policy-and-procedures best-practices supporting-document
                 report legal directives proposal standard specification])

      attribute :type, :string, values: TYPES
    end
  end
end
