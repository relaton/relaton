module Relaton
  module Bib
    module NamespaceHelper
      def self.included(base)
        base.extend(ClassMethods)
      end

      module ClassMethods
        # Computed, not memoized: a non-main Ractor may not set a class
        # instance variable (Ractor::IsolationError).
        def namespace
          Object.const_get name.split("::")[0..1].join("::")
        end
      end

      private

      def namespace
        self.class.namespace
      end
    end
  end
end
