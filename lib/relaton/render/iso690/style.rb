# frozen_string_literal: true

require "lutaml/model"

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
        HOUSE_GROUPS = { "dategroup" => %w[date] }.freeze
        # Engine capabilities the pack addresses; a resolver that lacks
        # one fails loudly instead of mis-rendering
        attribute :requires, :string, collection: true, default: []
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

        # An inherited kind rendered in the pack's own house composition
        # (relaton#742). The base kind's template supplies the element
        # list IN THE CLAUSE 8 ORDER; the pack's reference supplies every
        # element's expression. The composition walks the base order
        # over the reference: each element takes the separators that lead
        # from the previously placed one to it along the reference (the
        # pack's style, with the dropped elements' punctuation collapsed),
        # a house group stands in for the elements it names (the
        # creator-date {{dategroup}} for a kind's {{date}}), and a
        # parenthesized element the base order would move far from the
        # neighbour the reference attaches it to rides with that
        # neighbour (apa's "{{creator}} ({{date}})" keeps its date with
        # the creator). The reference's opening literal and its tail ride
        # along. The base's entry stands verbatim where the composition
        # finds nothing, and every non-template knob carries over.
        def compose_inherited(entry)
          keep = slots_of(entry.template)
          return entry if keep.empty?

          lead, tokens, originals, seps = reference_expressions
          return entry if tokens.empty?

          glued = glued_slots(tokens, seps, keep)
          used_groups = []
          emitted = +""
          cursor = -1
          keep.each do |slot|
            next if glued[slot] && keep.include?(glued[slot])

            group = HOUSE_GROUPS.find do |name, family|
              family.include?(slot) && tokens.include?(name) && !used_groups.include?(name)
            end&.first
            token = group || slot
            next unless tokens.include?(token)

            used_groups << group if group
            emitted << span(tokens, seps, cursor, token) << originals[tokens.index(token)]
            cursor = tokens.index(token)
            glued.each do |follower, predecessor|
              next unless predecessor == token && keep.include?(follower)

              emitted << span(tokens, seps, cursor, follower) << originals[tokens.index(follower)]
              cursor = tokens.index(follower)
            end
          end
          return entry if emitted.empty?

          composed = collapse(lead.to_s + emitted + tail(seps, cursor))
          TypeTemplate.new(
            type: entry.type, home: entry.home, template: composed,
            inherit: entry.inherit, creator_fallback: entry.creator_fallback,
            fallbacks: entry.fallbacks, production: entry.production,
            authorizer: entry.authorizer, no_place: entry.no_place,
          )
        end

        # The reference read as its tokens and the separators between
        # them: the literal opening it, each slot, the literal between
        # each consecutive pair, and the literal closing it
        def reference_expressions
          reference = templates.reference.to_s
          lead = reference[SLOT] ? reference[0...SLOT.match(reference).begin(0)] : ""
          tokens = []
          originals = []
          seps = []
          rest = reference
          while (m = SLOT.match(rest))
            tokens << m[1].delete("_").downcase
            originals << m[0]
            rest = rest[m.end(0)..]
            following = SLOT.match(rest)
            seps << (following ? rest[0...following.begin(0)] : rest)
          end
          [lead, tokens, originals, seps]
        end

        # A slot the reference parenthesizes that the base order would
        # move away from the neighbour it hangs on: the separator before
        # it opens a bracket the separator after it closes, and the base
        # kind does not keep the two adjacent (apa's date against its
        # creator; jis's "({{series}})." stays a standalone wrap - the
        # base keeps series next to where the reference put it)
        def glued_slots(tokens, seps, keep)
          tokens.each_with_object({}) do |token, glues|
            index = tokens.index(token)
            next if index.zero?

            opens = seps[index - 1].count("(") > seps[index - 1].count(")")
            closes = seps[index].count(")") > seps[index].count("(")
            next unless opens && closes
            next unless keep.include?(token) && keep.include?(tokens[index - 1])
            next if (keep.index(token) - keep.index(tokens[index - 1])).abs <= 1

            glues[token] = tokens[index - 1]
          end
        end

        # The reference's separators from the token at the cursor to the
        # token about to be placed (the dropped tokens' punctuation with
        # them, collapsed later)
        def span(tokens, seps, cursor, token)
          start = cursor == -1 ? 0 : cursor + 1
          finish = tokens.index(token)
          return "" if finish.nil? || finish < start

          seps[(cursor == -1 ? 0 : cursor)...finish].join
        end

        # The reference's tail from the last placed token
        def tail(seps, cursor)
          cursor >= 0 ? seps[cursor..].join : ""
        end

        # The removal's debris cleans up as the renderer's own terminator
        # would: a bracket pair its content was dropped from empties out
        # (the renderer's empty-pair drop), and removal-joined separator
        # runs collapse to one (its stacked-separator pass)
        def collapse(text)
          text = text.gsub(/[\(\[]\s*[\)\]]/, "")
          collapsed = nil
          while collapsed != text
            collapsed = text
            text = text.gsub(/([.,;:])\s*\1/, '\1')
          end
          text.rstrip
        end

        # The normalized slot names a template names
        def slots_of(template)
          template.to_s.scan(SLOT).flatten.map { |s| s.delete("_").downcase }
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
