# frozen_string_literal: true

module Relaton
  # Per-Ractor storage for the gem's lazy process-level state.
  #
  # A Ractor forbids sharing a mutable object through a constant, and a
  # non-main Ractor cannot read or set unshareable class/module instance
  # variables or class variables (Ractor::IsolationError). The gem's
  # lazy memos (the Db registry, logger configuration, schema versions,
  # index pool and file locks) therefore live in Ractor-local storage:
  # Ractor.current[] is isolated per Ractor and shared across the
  # threads of that Ractor, so every Ractor builds its own copy, no
  # mutable state crosses a Ractor boundary, and threads inside one
  # Ractor still share it.
  module RactorSupport
    # Key for the per-Ractor bag.
    STORE_KEY = :relaton_ractor_local

    module_function

    # True in the main Ractor, and on runtimes without Ractor
    # (e.g. non-GVL engines).
    def main_ractor?
      !defined?(::Ractor) || ::Ractor.main?
    end

    # The per-Ractor key/value store.
    def store
      if defined?(::Ractor)
        ::Ractor.current[STORE_KEY] ||= {}
      else
        Thread.current[STORE_KEY] ||= {}
      end
    end

    # The value stored under +key+, computed and stored by the block on
    # first access. The block result lives in this Ractor (no
    # Ractor-shareable requirement on values computed and read there).
    def fetch(key)
      s = store
      return s[key] if s.key?(key)

      s[key] = yield
    end

    # Seed the store in the loading Ractor: an eager value means the lazy
    # `||=` in #store can never race two threads into different stores.
    ::Ractor.current[STORE_KEY] = {} if defined?(::Ractor)
  end
end
