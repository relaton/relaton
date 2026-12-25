# frozen_string_literal: true

module Relaton
  # Tier 1 of the Ractor architecture (docs/ractor.md): global read-only
  # content. A load-time constant is shareable — readable by every Ractor —
  # only when it and everything it reaches is frozen. `[1].freeze` is not
  # shareable, and neither is `%w[a b].freeze` in a file without
  # `# frozen_string_literal: true`, because each element is still a mutable
  # String; a non-main Ractor reading either raises
  # `Ractor::IsolationError: can not access non-shareable objects in constant`.
  #
  # {deep_freeze} is the gem's one idiom for that, written at the declaration
  # so "is this constant shareable?" never depends on which literals a file
  # happens to spell. It freezes in place, at load time, in the main Ractor:
  # a constant declared with it is never mutated, by construction.
  #
  # A table of Procs is not tier 1 at all — a Proc is never shareable, since
  # its `self` is not. Such a table is Context
  # (`Relaton::Context.current.fetch(:slot) { build }`), built per Ractor;
  # the two model-declaration lambdas in `Bib::ItemShared` are the documented
  # exception (they are read only while the main Ractor loads a model).
  module Shareable
    # Freezes +value+ and every String, Symbol, Regexp, Array or Hash it
    # reaches, in place, and returns it, so it is written as a constant's
    # value:
    #
    #   PAGES_URL = Relaton::Shareable.deep_freeze("https://…")
    #   Doctype::TYPES = Relaton::Shareable.deep_freeze(%w[guide standard])
    #   SHORTTYPE = Relaton::Shareable.deep_freeze("Resolution" => "RES")
    #
    # @param value [String, Symbol, Regexp, Array, Hash] a literal table
    # @return [Object] the same object, frozen
    # @raise [ArgumentError] +value+ is not a literal table: an object with
    #   identity (a client, a URI, a parsed schema) is Context, not tier 1,
    #   and freezing it in place would break its owner
    def self.deep_freeze(value)
      case value
      when Hash
        value.each { |key, item| deep_freeze(key); deep_freeze(item) }
        value.freeze
      when Array
        value.each { |item| deep_freeze(item) }
        value.freeze
      when String, Symbol, NilClass, TrueClass, FalseClass, Numeric, Regexp
        value.freeze
      when Module
        # A class or module is shareable as it is, and freezing one would
        # break every later definition in it.
        value
      else
        raise ArgumentError,
              "Relaton::Shareable.deep_freeze freezes literal tables " \
              "(String, Symbol, Array, Hash); #{value.class} has identity " \
              "and belongs in Relaton::Context (docs/ractor.md)"
      end
    end
  end
end
