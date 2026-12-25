# frozen_string_literal: true

require "lutaml/model"

require_relative "../../shareable"

module Relaton
  module Render
    module Iso690
      # A citation style as an instance of the relaton-models CitationStyle
      # model: the citation scheme (name form, localized strings), the
      # citation and reference templates, and per-type template variants.
      # All rendering knowledge is data; the engine holds no styles, no
      # vocabularies, no localized strings.
      class Style < Lutaml::Model::Serializable
        autoload :NameForm, "relaton/render/iso690/style/name_form"
        autoload :Locale, "relaton/render/iso690/style/locale"
        autoload :Scheme, "relaton/render/iso690/style/scheme"
        autoload :TemplateMap, "relaton/render/iso690/style/template_map"
        autoload :SortRule, "relaton/render/iso690/style/sort_rule"
        autoload :TypeTemplate, "relaton/render/iso690/style/type_template"

        attribute :name, :string
        # The citation-style family the pack belongs to (iso690 | lncs |
        # chicago | ieee-sa | apa): selects the presentation-of-models
        # conventions the templates address
        attribute :family, :string, default: "iso690"
        # A named pack this one deltas over; resolved at load with the
        # documented merge semantics (#merge_delta)
        attribute :extends, :string
        # The pack the inherited kinds come from: a kind the base marks
        # as every pack's, and the pack does not declare, is inherited
        # from it at load (#inherit_base_kinds)
        BASE = "author-date"
        # The slot pattern every template names its elements by
        SLOT = /\{\{\s*([\w-]+)\s*\}\}/.freeze
        # The composite slots a pack's reference groups elements under,
        # by the elements they stand for: an inherited kind names its
        # elements one by one (the clause 8 tables), and a group survives
        # the composition when the kind names any element it stands for
        # (the creator-date {{dategroup}} of a kind that names {{date}})
        HOUSE_GROUPS = Relaton::Shareable.deep_freeze({ "dategroup" => %w[date] })
        WRAP_PAIRS = {
          "(" => ")", "（" => "）",
          "[" => "]", "［" => "］",
          "〔" => "〕",
        }.freeze
        SENTENCE_SEP = /[。.]\s*\z/.freeze
        # Engine capabilities the pack addresses; a resolver that lacks
        # one fails loudly instead of mis-rendering
        attribute :requires, :string, collection: true, default: []
        # The version of the citation-style language the instance is
        # written against (docs/citation-style.md, the Versioning
        # section). An instance naming a version this engine does not
        # speak is rejected at load; an instance naming none is the
        # pre-versioning generation and loads unchanged.
        attribute :language_version, :string
        # The language version this engine speaks. A breaking template
        # or scheme change of the language advances it, and an instance
        # written for a version other than this one fails loudly here
        # instead of mis-rendering.
        LANGUAGE_VERSION = "1.0"
        # Pack-declared taxonomy: wire type -> kind (aliasing or
        # fallthrough), consulted before the engine's Kinds table
        attribute :types, :hash, default: -> { {} }
        # Presentation-of-models selections: slot -> named engine rule
        attribute :rules, :hash, default: -> { {} }
        attribute :scheme, Scheme, default: -> { Scheme.new }
        attribute :templates, TemplateMap, default: -> { TemplateMap.new }
        attribute :per_type, TypeTemplate, collection: true, default: []
        attribute :sort_key, SortRule, collection: true, default: []

        key_value do
          map "name", to: :name
          map "family", to: :family
          map "extends", to: :extends
          map "requires", to: :requires
          map "language_version", to: :language_version
          map "types", to: :types
          map "rules", to: :rules
          map "scheme", to: :scheme
          map "templates", to: :templates
          map "perType", to: :per_type
          map "sortKey", to: :sort_key
        end

        # The index sort rules; creator then date when the style declares
        # none (the name-and-date default).
        def sort_keys
          return sort_key unless sort_key.empty?

          [SortRule.new(attribute: "creator"), SortRule.new(attribute: "date")]
        end

        # The ISO 690 kind of an item: the vocabulary's mapping, or
        # the style's declared kind for types the vocabulary does not
        # map (a flavor whose untyped items are not reports)
        def kind_for(type)
          declared_type = types[type.to_s]
          unless declared_type.to_s.empty?
            return Kinds.mapped?(declared_type) ? Kinds.kind_for(declared_type) :
              declared_type
          end

          return Kinds.kind_for(type) if Kinds.mapped?(type)

          declared = scheme.default_kind.to_s
          declared.empty? ? Kinds.kind_for(type) : declared
        end

        # Per-type template selection is a data lookup; unmatched types
        # fall back to the general reference template. When a kind has
        # home-flagged variants, the split is resolved by whether the item
        # carries the scheme's home document identifier.
        def template_for(type, home: nil)
          candidates = per_type.select { |t| t.type == type.to_s }
          if candidates.size > 1 && !home.nil?
            candidates = candidates.select { |t| (t.home || false) == home }
          end
          candidates.first&.template || templates.reference
        end

        def type_template_for(type)
          per_type.find { |t| t.type == type.to_s }
        end

        # The home split applies to the short cite as it does to the
        # reference template (a home standard's short cite is not an
        # external standard's)
        def short_template_for(type, home: nil)
          candidates = per_type.select { |t| t.type == type.to_s }
          if candidates.size > 1 && !home.nil?
            candidates = candidates.select { |t| (t.home || false) == home }
          end
          candidates.filter_map(&:short).first
        end

        # The absent-slot replacement text declared for a type, when any
        def fallback_for(type, slot)
          type_template_for(type)&.fallbacks&.[](slot.to_s)
        end

        def title_form_for(type)
          per_type.lazy.select { |t| t.type == type.to_s }
            .find { |t| t.title && !t.title.empty? }&.title
        end

        # First-creator name form: the style's declared name template with
        # the surname upcased, per the name-and-date convention.
        def render_name(surname:, given:)
          shown = scheme.name_form.surname_upcase ? surname.upcase : surname
          Template.new(templates.name).evaluate(
            "surname" => Template::Field[!shown.empty?, shown],
            "givennames" => Template::Field[!given.empty?, given],
          )
        end

        # The kinds the base marks as every pack's come to a pack that
        # declares no template for them. The clause 8 tables order every
        # resource type's elements; a program, a dataset or an
        # unpublished work named no template in most packs, and rendered
        # with the bare reference template it lost its location and its
        # access date. A kind the pack declares stands as written, home
        # variant included, and a kind the base does not mark keeps the
        # pack's own reference template as its fallback.
        def inherit_base_kinds(base)
          declared = per_type.map { |t| [t.type, t.home || false] }
          additions = base.per_type.select(&:inherit).reject do |t|
            declared.include?([t.type, t.home || false])
          end
          self.per_type = per_type + additions.map { |t| compose_inherited(t) }
          self
        end


        # The documented delta merge: perType entries merge per type
        # key (a delta re-declaring `article` never drops the base's
        # `monograph`); hash sections merge per key; scalars, templates
        # and rule selections replace; sortKey and requires union.
        # Deterministic and engine-portable.
        def merge_delta(base)
          merged_per_type = base.per_type.dup
          per_type.each do |delta|
            index = merged_per_type.find_index do |b|
              b.type == delta.type && (b.home || false) == (delta.home || false)
            end
            index ? merged_per_type[index] = delta : merged_per_type << delta
          end
          self.per_type = merged_per_type
          self.types = base.types.merge(types)
          self.rules = base.rules.merge(rules)
          merge_scheme(base)
          merge_templates(base)
          self.sort_key = (base.sort_key + sort_key).uniq
          self.requires = (base.requires + requires).uniq
          self
        end

        private

        # Composes an inherited clause-8 kind in this pack's house grammar
        # (relaton#742, relaton#813). The base kind supplies the full clause-8
        # element list and order (so packs whose generic reference omits
        # {{access}}, {{location}}, {{edition}}, {{medium}} or {{size}} never
        # lose them); the pack's reference supplies its default separator,
        # slot wrappers (({{series}}), （{{series}}）, ({{production}})),
        # house groups ({{dategroup}}), glued creator-date forms (apa's
        # "{{creator}} ({{date}})"), and adjacent-pair separators.
        def compose_inherited(entry)
          _base_lead, base_tokens, base_originals, base_seps =
            parse_template(entry.template)
          return entry if base_tokens.empty?

          ref_lead, ref_tokens, ref_originals, ref_seps =
            parse_template(templates.reference)
          return entry if ref_tokens.empty?

          clean_lead, wrappers, clean_seps, clean_tail =
            extract_wrappers(ref_lead, ref_tokens, ref_seps)
          default_sep = default_separator(clean_seps)
          order = composed_order(base_tokens, ref_tokens, clean_seps, wrappers)

          orig = {}
          base_tokens.each_with_index { |t, i| orig[t] = base_originals[i] }
          ref_tokens.each_with_index { |t, i| orig[t] = ref_originals[i] }

          composed = +clean_lead
          order.each_with_index do |token, i|
            if i.positive?
              composed << pair_separator(
                order[i - 1], token, ref_tokens, clean_seps,
                base_tokens, base_seps, default_sep
              )
            end
            open, close = wrappers[token]
            composed << "#{open}#{orig[token]}#{close}"
          end
          tail = if base_seps.last.empty?
                   clean_tail
                 else
                   clean_tail.empty? ? default_sep.rstrip : clean_tail
                 end
          composed << tail

          TypeTemplate.new(
            type: entry.type, home: entry.home, template: composed,
            inherit: entry.inherit, creator_fallback: entry.creator_fallback,
            fallbacks: entry.fallbacks, production: entry.production,
            authorizer: entry.authorizer, no_place: entry.no_place,
          )
        end

        def parse_template(source)
          text = source.to_s
          lead = text[SLOT] ? text[0...SLOT.match(text).begin(0)] : ""
          tokens = []
          originals = []
          seps = []
          rest = text
          while (m = SLOT.match(rest))
            tokens << m[1].delete("_").downcase
            originals << m[0]
            rest = rest[m.end(0)..]
            following = SLOT.match(rest)
            seps << (following ? rest[0...following.begin(0)] : rest)
          end
          [lead, tokens, originals, seps]
        end

        def extract_wrappers(lead, tokens, seps)
          wrappers = {}
          clean_lead = lead.dup
          clean_seps = seps.map(&:dup)
          tokens.each_with_index do |token, i|
            before = i.zero? ? clean_lead : clean_seps[i - 1]
            after = clean_seps[i]
            open = WRAP_PAIRS.keys.find do |ch|
              before.end_with?(ch) && after.start_with?(WRAP_PAIRS[ch])
            end
            next unless open

            close = WRAP_PAIRS[open]
            wrappers[token] = [open, close]
            if i.zero?
              clean_lead = before[0...-open.length]
            else
              clean_seps[i - 1] = before[0...-open.length]
            end
            clean_seps[i] = after[close.length..]
          end
          clean_tail = clean_seps.pop.to_s
          [clean_lead, wrappers, clean_seps, clean_tail]
        end

        def default_separator(clean_seps)
          sentence = clean_seps.select { |s| s.match?(SENTENCE_SEP) }
          sentence.empty? ? ". " : sentence.tally.max_by { |s, n| [n, s.length] }.first
        end

        def composed_order(base_tokens, ref_tokens, clean_seps, wrappers)
          order = base_tokens.dup
          HOUSE_GROUPS.each do |group, family|
            g_idx = ref_tokens.index(group)
            next unless g_idx && (order & family).any?

            first_idx = order.index { |t| family.include?(t) }
            order.reject! { |t| family.include?(t) }
            pred = g_idx.positive? ? ref_tokens[g_idx - 1] : nil
            pred_idx = pred ? order.index(pred) : nil
            if pred_idx && !clean_seps[g_idx - 1].match?(SENTENCE_SEP) &&
               (first_idx - pred_idx).abs > 1
              order.insert(pred_idx + 1, group)
            else
              order.insert(first_idx, group)
            end
          end

          wrappers.each_key do |slot|
            s_idx = ref_tokens.index(slot)
            next unless s_idx&.positive? && order.include?(slot)

            pred = ref_tokens[s_idx - 1]
            next unless order.include?(pred)
            next if clean_seps[s_idx - 1].match?(SENTENCE_SEP)

            cur_idx = order.index(slot)
            pred_idx = order.index(pred)
            next if (cur_idx - pred_idx).abs <= 1

            order.delete_at(cur_idx)
            order.insert(order.index(pred) + 1, slot)
          end
          order
        end

        def pair_separator(prev_slot, next_slot, ref_tokens, clean_seps,
                           base_tokens, base_seps, default_sep)
          if (ri = ref_tokens.index(prev_slot)) && ref_tokens[ri + 1] == next_slot
            ref_sep = clean_seps[ri]
            if ref_sep == default_sep &&
               base_tight_join?(prev_slot, next_slot, base_tokens, base_seps)
              return ""
            end
            return ref_sep
          end

          if prev_slot == "creator" && (ci = ref_tokens.index("creator")) &&
             !clean_seps[ci].to_s.empty? && !clean_seps[ci].match?(SENTENCE_SEP)
            return clean_seps[ci]
          end

          return "" if base_tight_join?(prev_slot, next_slot, base_tokens, base_seps)

          default_sep
        end

        def base_tight_join?(prev_slot, next_slot, base_tokens, base_seps)
          bi = base_tokens.index(prev_slot)
          !bi.nil? && base_tokens[bi + 1] == next_slot && base_seps[bi].empty?
        end

        def merge_scheme(base)
          fresh = NameForm.new
          NameForm.attributes.each_key do |attr|
            val = scheme.name_form.send(attr)
            next unless val == fresh.send(attr)

            base_val = base.scheme.name_form.send(attr)
            scheme.name_form.send("#{attr}=", base_val) if
              base_val != fresh.send(attr)
          end

          scheme.system = base.scheme.system if scheme.system.to_s.empty?
          scheme.short_from_reference = base.scheme.short_from_reference unless
            scheme.short_from_reference
          scheme.home_docid_type = base.scheme.home_docid_type if
            Array(scheme.home_docid_type).empty?
          scheme.default_kind = base.scheme.default_kind if
            scheme.default_kind.to_s.empty?

          locale = scheme.locale
          base_locale = base.scheme.locale
          locale.conj ||= base_locale.conj
          locale.others ||= base_locale.others
          locale.no_date ||= base_locale.no_date
          locale.no_author ||= base_locale.no_author
          locale.in_str ||= base_locale.in_str
          locale.at ||= base_locale.at
          locale.available_at ||= base_locale.available_at
          # delta labels win per key; the base's label map only fills
          # gaps. Hash#merge! yields |key, receiver, other|, so the
          # delta value is the second argument.
          locale.labels.merge!(base_locale.label_map) { |_k, delta, _base| delta }
          # a delta's named attributes assert over the inherited labels
          locale.named_label_map.each_key { |k| locale.labels.delete(k) }
          locale.punct = (base_locale.punct || {}).merge(locale.punct || {})
        end

        def merge_templates(base)
          fresh = TemplateMap.new
          TemplateMap.attributes.each_key do |attr|
            val = templates.send(attr)
            base_val = base.templates.send(attr)
            next unless val == fresh.send(attr) && base_val != fresh.send(attr)

            templates.send("#{attr}=", base_val)
          end
        end

        class << self
          def load(name_or_path, seen = [])
            path = style_path(name_or_path) or
              raise ArgumentError, "unknown style #{name_or_path}"
            style = from_yaml(File.read(path))
            check_language_version(style)
            unless style.extends.to_s.empty?
              style.extends.split(/\s+/).each do |base_name|
                raise ArgumentError,
                      "circular extends #{base_name}" if seen.include?(base_name)

                style.merge_delta(load(base_name, seen + [base_name]))
              end
            end
            return style if base_pack?(path)

            style.inherit_base_kinds(load(BASE, seen + [BASE]))
          end

          def base_pack?(path)
            File.basename(path.to_s, ".yml") == BASE
          end

          def check_language_version(style)
            v = style.language_version
            return if v.nil? || v == LANGUAGE_VERSION

            raise ArgumentError,
                  "style #{style.name.inspect} is written for " \
                  "citation-style language #{v}; this engine speaks " \
                  "#{LANGUAGE_VERSION}"
          end

          private

          def style_path(name)
            file = File.join(__dir__, "styles", "#{name}.yml")
            return file if File.file?(file)

            name if name.is_a?(String) && File.file?(name)
          end
        end
      end
    end
  end
end
