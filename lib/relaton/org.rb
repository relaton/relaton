# frozen_string_literal: true

require "relaton/version"

# Relaton::Org holds the vocabularies of the organizational-unit record
# (relaton/relaton#661, relaton/relaton#668): the kinds, statuses, document
# functions, member roles, event types, liaison types and identifier schemes
# that every standards body's units are described with, each as a versioned
# scheme in data; the record itself (Relaton::Org::Unit, relaton/relaton#669);
# and the shapes, schema, ontology and context generated from it
# (Relaton::Org::Schema).
module Relaton
  module Org
    class Error < StandardError; end

    autoload :Schemes, "relaton/org/schemes"
    autoload :Unit, "relaton/org/unit"
    autoload :Parsers, "relaton/org/parsers"
    autoload :Schema, "relaton/org/schema"
    autoload :Index, "relaton/org/index"
    autoload :Query, "relaton/org/query"
    autoload :Manifest, "relaton/org/manifest"
    autoload :Backfill, "relaton/org/backfill"
    autoload :Migration, "relaton/org/migration"
    autoload :Provenance, "relaton/org/provenance"
    autoload :Resolver, "relaton/org/resolver"
  end
end
