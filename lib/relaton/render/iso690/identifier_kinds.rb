# frozen_string_literal: true

require_relative "../../shareable"

module Relaton
  module Render
    module Iso690
      # Standard and persistent identifiers (ISO 690 clause 7.11): each
      # identifier kind carries its own rendering method. Kinds are keyed by
      # the docidentifier's type attribute — never guessed from content.
      # Flavors register additional kinds (e.g. Pubid::Iala's MRN).
      module IdentifierKinds
        # The rendering of each kind is a prefix and the identifier's own
        # content: a DOI is a resolver URL, an ISBN/ISSN names its scheme, a
        # URN or an MRN prints as written (an empty prefix). The table is data,
        # deep-frozen, so every Ractor reads the same objects: a table of
        # Procs is never shareable, and a worker rendering a citation would
        # raise on it (docs/ractor.md).
        PREFIXES = Relaton::Shareable.deep_freeze(
          "DOI" => "https://doi.org/",
          "ISBN" => "ISBN ",
          "ISSN" => "ISSN ",
          "URN" => "",
          "MRN" => "",
        )

        class << self
          # @param docidentifier [Relaton::Bib::Docidentifier]
          # @return [String] the identifier in the form its kind renders
          def render(docidentifier)
            content = docidentifier.content.to_s
            prefix = PREFIXES[docidentifier.type]
            prefix ? "#{prefix}#{content}" : content
          end
        end
      end
    end
  end
end
