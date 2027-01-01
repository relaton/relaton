# frozen_string_literal: true

module Relaton
  # The lazy namespace module of a flavor (relaton#1014).
  #
  # `relaton.rb` gives every flavor (`Relaton::Iso`, `Relaton::Gb`, …) a
  # namespace module built here instead of a `Relaton.autoload`. A processor
  # file reopens its flavor module to define `Processor`; reopening a
  # `Relaton.autoload`ed module fired the autoload and loaded the flavor's
  # whole model tree, so the first `Db::Registry.instance` loaded every
  # flavor (~1 s of require work cold).
  #
  # A namespace module built here is safe to reopen: the processor file
  # defines `Processor` inside it without loading anything else, and the
  # flavor's file is required on the first missing constant
  # (`Relaton::Iso::Bibliography`) or missing module method
  # (`Relaton::Iso.grammar_hash`).
  module LazyFlavor
    # Module => flavor file path. Filled by relaton.rb while it builds the
    # namespaces and frozen there before any Ractor can exist, so workers
    # read it as shareable data.
    PATHS = {}

    # The hooks extended onto each lazy flavor module.
    module Hooks
      def const_missing(name)
        loaded = Relaton::LazyFlavor.load self, name
        return const_get(name, false) if loaded && const_defined?(name, false)

        raise NameError, "uninitialized constant #{self}::#{name}"
      end

      def method_missing(name, *args, **kwargs, &block)
        Relaton::LazyFlavor.load self, name
        begin
          callable = singleton_class.instance_method(name)
        rescue NameError
          return super
        end
        callable.bind(self).call(*args, **kwargs, &block)
      end

      def respond_to_missing?(name, include_private = false)
        Relaton::LazyFlavor.load self, name
        singleton_class.method_defined?(name) ||
          (include_private && singleton_class.private_method_defined?(name)) ||
          super
      end
    end

    class << self
      # Make +mod+ the lazy namespace of the flavor file +path+. A module
      # the process already defined is reused (hooks extended onto it).
      #
      # @param mod [Module] the flavor's namespace module
      # @param path [String] the flavor file, e.g. "relaton/iso"
      # @return [Module] +mod+
      def register(mod, path)
        mod.extend Hooks unless mod.singleton_class.ancestors.include?(Hooks)
        PATHS[mod] = path
        mod
      end

      # The flavor file of a lazy namespace module, or nil.
      #
      # @param mod [Module]
      # @return [String, nil]
      def path(mod)
        PATHS[mod]
      end

      # Require the flavor file of +mod+ once.
      #
      # @param mod [Module] the lazy namespace module
      # @param _name [Symbol] the missing constant or method (diagnostics)
      # @return [Boolean] true when this call required the file
      def load(mod, _name)
        file = PATHS[mod]
        return false unless file

        require file
      end
    end
  end
end
