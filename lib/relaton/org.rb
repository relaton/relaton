# frozen_string_literal: true

# Relaton::Org holds the vocabularies of the organizational-unit record
# (relaton/relaton#661, relaton/relaton#668): the kinds, statuses, document
# functions, member roles, event types, liaison types and identifier schemes
# that every standards body's units are described with, each as a versioned
# scheme in data. The unit record itself (Relaton::Org::Unit) is the next step.
module Relaton
  module Org
    class Error < StandardError; end

    autoload :Schemes, "relaton/org/schemes"
  end
end
