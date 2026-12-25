require_relative "../shareable"

module Relaton
  module Gost
    # GOST document types. The value is carried in the inherited
    # `content` attribute. The list mirrors the categories GOST
    # publishes (interstate GOST, Russian national GOST R,
    # preliminary standards, methodological documents).
    class Doctype < Bib::Doctype
      TYPES = Relaton::Shareable.deep_freeze(%w[
        interstate
        national
        preliminary
        methodological
      ])
    end
  end
end
