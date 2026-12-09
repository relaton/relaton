# frozen_string_literal: true

module Relaton
  module Org
    # The readers of the registers the standards bodies publish, one per body:
    # each reads one feed and states what the feed states as unit records, and
    # what the feed does not state as a fact the register infers, with the
    # certainty that inference has.
    module Parsers
      autoload :Cen, "relaton/org/parsers/cen"
      autoload :Etsi, "relaton/org/parsers/etsi"
      autoload :Iso, "relaton/org/parsers/iso"
      autoload :Ietf, "relaton/org/parsers/ietf"
      autoload :Iec, "relaton/org/parsers/iec"
      autoload :ThreeGpp, "relaton/org/parsers/three_gpp"
      autoload :Oasis, "relaton/org/parsers/oasis"
      autoload :Ogc, "relaton/org/parsers/ogc"
      autoload :Itu, "relaton/org/parsers/itu"
      autoload :W3c, "relaton/org/parsers/w3c"
      autoload :Astm, "relaton/org/parsers/astm"
      autoload :Ecss, "relaton/org/parsers/ecss"
      autoload :Un, "relaton/org/parsers/un"
      autoload :Ieee, "relaton/org/parsers/ieee"
      autoload :SnapshotRule, "relaton/org/parsers/snapshot_rule"
      autoload :Provenance, "relaton/org/parsers/provenance"
    end
  end
end
