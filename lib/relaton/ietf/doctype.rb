require_relative "../shareable"

module Relaton
  module Ietf
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[rfc internet-draft])

      attribute :type, :string, values: TYPES
    end
  end
end
