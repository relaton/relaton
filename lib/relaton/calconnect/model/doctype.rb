require_relative "../../shareable"

module Relaton
  module Calconnect
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%W[
        directive guide specification standard report administrative amendment technical\scorrigendum advisory
      ])

      attribute :type, :string, values: TYPES
    end
  end
end
