# frozen_string_literal: true

# Tier 1's one helper is loaded with tier 2's owner: every entry point and
# every flavor file requires this file (directly or through relaton/bib,
# relaton/index, relaton/core/processor), so `Relaton::Shareable.deep_freeze` is
# defined before any of them declares a constant with it.
require_relative "shareable"

module Relaton
  # The Ractor Context architecture (docs/ractor.md), tier 2: everything
  # mutable or with identity — configuration, the flavor registry, index
  # pools, file locks, parse memos, loaded tables. One Context per Ractor,
  # owned by that Ractor and shared by its threads; a Context object never
  # crosses a Ractor boundary.
  #
  # Tier 1 of the architecture — global read-only data (Relaton::SCHEMA_VERSIONS,
  # the stdlib severity table, Db::Registry::SUPPORTED_GEMS, i18n tables) —
  # lives outside: load-time constants, deep-frozen and shareable, read by
  # every Ractor unchanged.
  #
  # Configuration may cross, but only explicitly and safely: {Context.seal}
  # publishes a shareable **value** snapshot of this Ractor's configuration
  # — the class to rebuild and the listed attributes, never the live
  # objects (Ractor.make_shareable freezes what it reaches, in place) — the
  # snapshot is handed to +Ractor.new+ as an argument, and {Context.adopt}
  # rebuilds each configuration as the receiving Ractor's own. Without that
  # call a worker builds its own defaults from the environment — main-Ractor
  # configuration does not propagate implicitly.
  class Context
    # The per-Ractor storage key.
    KEY = :relaton_context

    # Raised by {.seal} for a configuration attribute that is not a plain
    # value (string, number, boolean, nil, class): making such an object
    # shareable freezes it in place, which a worker's copy must never do
    # to the sealing Ractor's object.
    class Unsealable < ArgumentError; end

    # The slots {.seal} may publish and the attributes that cross for each:
    # the class to rebuild from and its plain-value attributes. A slot
    # outside the table — the logger pool (an IO holder), the registries,
    # the index pool, the file locks, the equivalence tables, the parse
    # memos — is never shared; a new configuration attribute is shared only
    # once it is listed here.
    #
    # Tier 1, so it is deep-frozen: {.seal} may run in any Ractor (a worker
    # sealing for its own sub-workers reads this table there).
    SEALABLE = Relaton::Shareable.deep_freeze(
      db_configuration: ["Relaton::Db::Configuration", %i[use_api api_host api_timeout offline]],
      index_config: ["Relaton::Index::Config", %i[storage storage_dir filename build_sidecar_in_child sqlite_index]],
      sdo_configuration: ["Relaton::Sdo::Config", %i[url storage storage_dir ttl]],
    )

    class << self
      # The calling Ractor's context. Threads inside one Ractor share it;
      # on engines without Ractor the process has a single context.
      def current
        if defined?(::Ractor)
          ractor = ::Ractor.current
          ractor[KEY] ||= new
          ractor[KEY]
        else
          @current ||= new
        end
      end

      # Seed the loading Ractor's context eagerly, so the lazy `||=` in
      # {.current} cannot race two of its threads into two contexts. A
      # non-main Ractor seeds on its first {.current} — call it once at the
      # top of the Ractor block, before spawning threads inside it.
      def seed
        ::Ractor.current[KEY] = new if defined?(::Ractor)
      end

      # A shareable value snapshot of this Ractor's configuration for
      # +Ractor.new+ arguments: +snapshot = Context.seal+ then
      # +Ractor.new(snapshot) { |s| Relaton::Context.adopt(s) }+. A slot no
      # configuration entry point has touched is not in the snapshot, so an
      # adopted worker rebuilds it from the environment like any Ractor
      # would. The live configuration is left exactly as it was.
      #
      # @return [Hash{Symbol => Hash}] slot → `{ class: Class, values: Hash }`
      # @raise [Unsealable] a listed attribute holds an object that is not a
      #   plain value
      def seal
        snapshot = current.slots.slice(*SEALABLE.keys).to_h do |slot, config|
          klass_name, attributes = SEALABLE[slot]
          values = attributes.each_with_object({}) do |attribute, hash|
            hash[attribute] = sealed_value(config.public_send(attribute), slot, attribute)
          end
          [slot, { class: Object.const_get(klass_name), values: values }]
        end
        return snapshot unless defined?(::Ractor)

        ::Ractor.make_shareable(snapshot)
      end

      # Rebuild this Ractor's configuration from a {.seal} snapshot. Every
      # value is copied mutable: the worker reads the sealing Ractor's
      # configuration and may change its own afterwards, and nothing of
      # either Ractor's configuration is shared.
      #
      # @param snapshot [Hash] a {.seal} snapshot
      # @return [Context] this Ractor's context
      # @raise [ArgumentError] the argument is not a sealed snapshot
      def adopt(snapshot)
        shareable = if defined?(::Ractor)
                      ::Ractor.shareable?(snapshot)
                    else
                      snapshot.frozen?
                    end
        raise ArgumentError, "Context.adopt expects a Context.seal snapshot" unless shareable

        snapshot.each do |slot, sealed|
          config = sealed[:class].new
          sealed[:values].each do |attribute, value|
            config.public_send(:"#{attribute}=", mutable_copy(value))
          end
          current.set(slot, config)
        end
        current
      end

      private

      # The value that crosses for an attribute: strings and arrays are
      # copied (the snapshot is frozen, the live configuration is not),
      # other plain values pass as they are, and anything else is refused.
      def sealed_value(value, slot, attribute)
        case value
        when String then value.dup
        when Array then value.map { |item| sealed_value(item, slot, attribute) }
        when Hash
          value.each_with_object({}) do |(key, item), hash|
            hash[sealed_value(key, slot, attribute)] = sealed_value(item, slot, attribute)
          end
        when Numeric, TrueClass, FalseClass, NilClass, Module then value
        else
          raise Unsealable,
                "#{slot}.#{attribute} is a #{value.class}; Context.seal shares plain values only"
        end
      end

      # A worker's copy of a sealed value: strings mutable again, containers
      # copied, plain values as they are.
      def mutable_copy(value)
        case value
        when String then value.dup
        when Array then value.map { |item| mutable_copy(item) }
        when Hash
          value.each_with_object({}) do |(key, item), hash|
            hash[mutable_copy(key)] = mutable_copy(item)
          end
        else
          value
        end
      end
    end

    def initialize
      @slots = {}
    end

    # The value under +key+, computed and stored by the block on first
    # access. The result belongs to this Ractor; only shareable values may
    # be stored that are also read elsewhere.
    def fetch(key)
      return @slots[key] if @slots.key?(key)

      @slots[key] = yield
    end

    # Store +value+ under +key+ ({.adopt} installs its copies here).
    def set(key, value)
      @slots[key] = value
    end

    # Drop the slot: the next access rebuilds it from its owner's default.
    def reset(key)
      @slots.delete(key)
    end

    # The materialized slots.
    #
    # @return [Hash]
    def slots
      @slots
    end
  end
end

# The loading Ractor's context exists before any use, so the lazy `||=` in
# .current has nothing to race.
Relaton::Context.seed
