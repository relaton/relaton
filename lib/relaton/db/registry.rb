require_relative "../core/request_error"
require_relative "../context"

module Relaton
  class Db
    class Registry
      SUPPORTED_GEMS = %w[
        relaton/gb relaton/iec relaton/ietf relaton/iso
        relaton/itu relaton/nist relaton/ogc relaton/calconnect
        relaton/omg relaton/un relaton/w3c relaton/nema relaton/ieee
        relaton/ansi
        relaton/niso relaton/iho relaton/bipm relaton/ecma relaton/cie
        relaton/astm relaton/asme relaton/aami relaton/api
        relaton/asd_stan relaton/aia relaton/amca relaton/ashrae relaton/csa
        relaton/bsi relaton/cen relaton/iana relaton/3gpp
        relaton/oasis relaton/doi relaton/jis relaton/xsf
        relaton/ccsds relaton/etsi relaton/isbn relaton/plateau
        relaton/oiml relaton/jcgm relaton/easc relaton/gost relaton/adobe
        relaton/iala relaton/evs relaton/sae relaton/eu relaton/arxiv
        relaton/wmo relaton/bsh
      ].each(&:freeze).freeze

      # Per-Ractor: the registry holds the registered flavor processors
      # and cannot be shared across Ractors (a process-global Singleton
      # raises Ractor::IsolationError on its state). Every Ractor builds
      # its own registry from the installed flavor processors (Relaton::
      # Context); each class (e.g. a clone) keeps its own.
      def self.instance
        instances = Relaton::Context.current.fetch(:db_registries) { {}.compare_by_identity }
        instances[self] ||= new
      end

      attr_reader :processors

      def initialize
        @processors = {}
        register_gems
      end

      def register_gems
        SUPPORTED_GEMS.each do |b|
          register processor_class(b)
        rescue LoadError => e
          Util.error "backend #{b} not present\n" \
                     "#{e.message}\n#{e.backtrace.join "\n"}"
        end
      end

      # The flavor's processor class. The main Ractor loads ONLY the
      # lightweight processor file; its heavy flavor code is lazy-required
      # inside the processor's methods, so `require "relaton"` never eagerly
      # loads every flavor.
      #
      # A non-main Ractor reads the class that the main Ractor's require
      # already defined: `require` there costs ~0.7 ms per path (~30 ms for
      # the 43 flavors — the whole per-Ractor registry rebuild, relaton#878),
      # while the constant is process-wide. It requires a processor only when
      # the flavor module does not define `Processor` yet (relaton#1014:
      # the flavor module is a lazy namespace module, so defining the
      # processor never loads the flavor file).
      def processor_class(gem)
        mod = gem_to_module_path(gem)
        main_ractor = !defined?(::Ractor) || ::Ractor.current == ::Ractor.main
        if main_ractor
          require "#{gem}/processor"
          return Kernel.const_get("#{mod}::Processor")
        end

        flavor = Kernel.const_get(mod, false)
        if flavor.const_defined?(:Processor, false)
          flavor.const_get(:Processor, false)
        else
          require "#{gem}/processor"
          Kernel.const_get("#{mod}::Processor")
        end
      rescue NameError
        require "#{gem}/processor"
        Kernel.const_get("#{mod}::Processor")
      end

      def register(processor)
        raise Error unless processor < Core::Processor

        p = processor.new
        return if processors[p.short]

        Util.debug("processor \"#{p.short}\" registered")
        processors[p.short] = p
      end

      def find_processor(short)
        processors[short.to_sym]
      end

      # @return [Array<Symbol>]
      def supported_processors
        processors.keys
      end

      #
      # Search a rpocessos by dataset name
      #
      # @param [String] dataset
      #
      # @return [Relaton::Core::Processor, nil]
      #
      def find_processor_by_dataset(dataset)
        processors.values.detect { |p| p.datasets&.include? dataset }
      end

      #
      # Find processor by type
      #
      # @param type [String]
      # @return [Relaton::Core::Processor]
      def by_type(type)
        # Case-insensitive: a prefix can be mixed case (`arXiv`, `Adobe`),
        # and the CLI upcases `--type`.
        return unless type

        processors.values.detect { |v| v.prefix.casecmp?(type.to_s) }
      end

      def [](stdclass)
        processors[stdclass]
      end

      #
      # Find processor by reference or prefix
      #
      # @param [String] ref reference or prefix
      #
      # @return [Relaton::Core::Processor] processor
      #
      def processor_by_ref(ref)
        processors[class_by_ref(ref)]
      end

      #
      # The processor whose pubid class the identifier belongs to. Only the
      # generic `Pubid::AllPartsIdentifier`, which belongs to no flavor, is
      # matched through the document it wraps (`#root`). Any other identifier
      # is matched by its own class: the `#root` of an adoption is the adopted
      # document, so `CEN ISO/TS 21003-7` would otherwise be filed as ISO.
      #
      # @param pubid [Pubid::Identifier]
      # @return [Relaton::Core::Processor, nil]
      #
      def processor_by_pubid(pubid)
        generic = pubid.instance_of?(::Pubid::AllPartsIdentifier)
        id = generic ? pubid.root : pubid
        processors.values.detect do |processor|
          klass = processor.pubid_class
          klass && id.is_a?(klass)
        end
      end

      #
      # Route a reference to its flavor (relaton#205).
      #
      # 1. The reference is parsed with pubid. Only the parsing flavor's own
      #    **exact** parse counts (#exact_parse): `Pubid.parse` falls back to a
      #    partial parse by any flavor (`ATN5014` as `IEC ATN5014`), and a
      #    permissive grammar reads another publisher's string exactly
      #    (`ISO REF` as IEC).
      # 2. The parse routes by class ancestry (#processor_by_pubid), so the
      #    registration order does not matter.
      # 3. A co-published identifier routes to the co-publisher its printed
      #    form names first (`ISO/IEC …` → ISO, `IEC/ISO …` → IEC). This is
      #    relaton's routing policy (#205): there is no canonical form of the
      #    identifier, pubid does not route records (pubid#469), and
      #    `Pubid.parse` tries the owners of a joint prefix in alphabetical
      #    order.
      # 4. Otherwise the prefix regex (#class_by_ref) routes: a combined
      #    reference, the `PREFIX(code)` wrapper, a spelling a flavor
      #    normalizes, a flavor's free text.
      #
      # @param reference [String]
      # @return [Array(Symbol, Pubid::Identifier)] the standard class, and the
      #   parsed pubid when it is that flavor's own exact parse (else nil)
      # @raise [Relaton::UnknownReferenceError] no flavor recognizes it
      #
      def route(reference) # rubocop:disable Metrics/CyclomaticComplexity
        parsed = exact_parse reference
        stdclass = parsed && class_by_parsed(parsed, reference)
        parsed = nil unless stdclass
        lead = joint_lead reference
        return [lead, stdclass == lead ? parsed : nil] if lead
        return [stdclass, parsed] if stdclass

        stdclass = class_by_ref(reference)
        raise UnknownReferenceError, reference unless stdclass

        [stdclass, nil]
      end

      # Find processor by refernce or prefix
      #
      # @param ref [String] reference or prefix
      #
      # @return [Symbol, nil] standard class name
      #
      def class_by_ref(ref)
        ref = Regexp.last_match(1) if ref =~ /^\w+\((.*)\)$/
        @processors.each do |class_name, processor|
          return class_name if /^(urn:)?#{processor.prefix}\b/i.match?(ref) ||
            processor.defaultprefix.match(ref)
        end
        Util.info "`#{ref}` does not have a recognised prefix", key: ref
        nil
      end

      #
      # Global prefix register (relaton-db#103): all processors that own the
      # given global prefix, matched case-insensitively and exactly (unlike
      # #class_by_ref, which matches a prefix at the start of a full reference).
      # Ordered by registration order (SUPPORTED_GEMS), so results are
      # deterministic. Lazy: never dereferences a flavor constant.
      #
      # @param prefix [String]
      # @return [Array<Relaton::Core::Processor>]
      #
      def processors_by_prefix(prefix)
        key = prefix.to_s.strip.upcase
        processors.values.select do |processor|
          processor.prefixes.any? { |pref| pref.upcase == key }
        end
      end

      #
      # Flavor modules (e.g. Relaton::Iso) that own the given global prefix.
      # Each flavor is a lazy namespace module (Relaton::LazyFlavor): reading a
      # constant or module method of the returned module loads the flavor's
      # file, while the module itself stays unloaded. Callers that must stay
      # lazy should use #processors_by_prefix instead.
      #
      # @param prefix [String]
      # @return [Array<Module>]
      #
      def flavors_by_prefix(prefix)
        processors_by_prefix(prefix).map { |processor| flavor_module(processor) }
      end

      #
      # The flavor that serves a publisher's catalog: the processor whose own
      # prefix is the publisher (`IEC` → `:relaton_iec`). Nil for a publisher
      # no flavor serves (`HL7`, `OECD`). Used for a co-publisher (relaton#205).
      #
      # @param publisher [String]
      # @return [Symbol, nil] the standard class
      #
      def class_by_publisher(publisher)
        processors_by_prefix(publisher)
          .detect { |processor| processor.prefix.casecmp?(publisher) }&.short
      end

      private

      # The reference parsed by pubid, when the parse renders the reference
      # back (pubid's round-trip test). pubid itself is loaded here, not at
      # registration. `Pubid.parse` raises a plain ArgumentError for a URN no
      # flavor owns (`urn:foo:bar`): that is no parse either.
      #
      # @param reference [String]
      # @return [Pubid::Identifier, nil]
      def exact_parse(reference)
        require "pubid"
        parsed = ::Pubid.parse reference
        parsed if parsed.to_s == reference
      rescue ArgumentError, ::Pubid::Errors::Error
        nil
      end

      # Whether the flavor of +pubid+ owns a prefix +reference+ starts with.
      def claims?(pubid, reference)
        flavor = ::Pubid.const_get pubid.class.name.split("::")[1]
        return false unless flavor.respond_to?(:prefixes)

        flavor.prefixes.any? { |pref| prefix_of?(pref, reference) }
      end

      # A prefix matches when the reference ends there or goes on with a
      # separator, or when the prefix itself ends with one (`doi:10.…`).
      def prefix_of?(prefix, reference)
        return false unless reference.start_with?(prefix)

        rest = reference[prefix.length]
        rest.nil? || !alnum?(rest) || !alnum?(prefix[-1])
      end

      def alnum?(char)
        char.match?(/[[:alnum:]]/)
      end

      # The flavor of an exact parse, when the parse is that flavor's own: the
      # flavor claims the reference by one of its prefixes, or its identifiers
      # print without one (Core::Processor#bare_identifiers?). A permissive
      # grammar reads other publishers' strings exactly (`ISO REF` as IEC,
      # `ABC 123456` as GB, a bare DOI as UN), but it does not claim them.
      #
      # @param pubid [Pubid::Identifier]
      # @param reference [String]
      # @return [Symbol, nil] the standard class
      def class_by_parsed(pubid, reference)
        processor = processor_by_pubid(pubid) or return
        return unless processor.bare_identifiers? || claims?(pubid, reference)

        processor.short
      end

      # The co-publisher that a joint prefix names first (`ISO/IEC 27001` →
      # ISO). Nil unless the reference starts with a prefix several flavors
      # own.
      #
      # @param reference [String]
      # @return [Symbol, nil] the standard class
      def joint_lead(reference)
        prefix = joint_prefixes.detect do |pref|
          reference == pref || reference.start_with?("#{pref} ")
        end
        return unless prefix

        class_by_publisher prefix.split("/").first
      end

      # Prefixes that more than one flavor owns (`ISO/IEC`, `ISO/IEC/IEEE`),
      # longest first.
      #
      # @return [Array<String>]
      def joint_prefixes
        @joint_prefixes ||= processors.values.flat_map(&:prefixes).uniq
          .select { |pref| pref.include?("/") && joint?(pref) }
          .sort_by { |pref| -pref.size }
      end

      def joint?(prefix)
        processors_by_prefix(prefix).size > 1
      end

      # The flavor namespace for a processor: the module enclosing its class.
      # Relaton::Iso::Processor -> Relaton::Iso. Derived from the class name so
      # there's no @short string-munging and no 3gpp special case.
      #
      # @param processor [Relaton::Core::Processor]
      # @return [Module]
      def flavor_module(processor)
        Object.const_get processor.class.name.split("::")[0..-2].join("::")
      end

      # A gem path's module name: `relaton/asd_stan` is `Relaton::AsdStan`,
      # `relaton/3gpp` is `Relaton::ThreeGpp`. A segment that is a word of its
      # own is capitalized, and a snake_case segment capitalizes each word.
      def gem_to_module_path(gem_name)
        gem_name.split("/").map do |part|
          part.split("_").map { |word| word.capitalize.sub("3gpp", "ThreeGpp") }
            .join
        end.join("::")
      end
    end
  end
end
