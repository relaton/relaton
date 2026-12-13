# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      # Base data element (ISO 690 clause 7). An element wraps typed data
      # taken from the relaton model instance; #present? is the omission
      # predicate, #render the element's formatting method. Punctuation
      # between elements belongs to the kind/style, not the element.
      class Element
        def initialize(model, style:, i18n:, kind: nil, short: false,
                       elements: {}, unit_resolver: nil)
          @model = model
          @style = style
          @i18n = i18n
          @kind = kind
          @short = short
          @elements = elements
          @unit_resolver = unit_resolver
        end

        def present?
          false
        end

        def render
          nil
        end

        private

        def localized(value)
          value&.content.to_s
        end

        # Localizable values scoped to the render language: the variants
        # declared in that language, or all of them when none matches
        def titles_in_lang(values)
          titles = Array(values)
          in_lang = titles.select { |t| Array(t.language).include?(@i18n.lang) }
          in_lang.empty? ? titles : in_lang
        end

        def contributors(role, model = @model)
          Array(model.contributor).select { |c| has_role?(c, role) }
        end

        def has_role?(contributor, role)
          Array(contributor.role).any? do |r|
            r.is_a?(String) ? r == role : r.type == role
          end
        end

        def org_name(contributor)
          shown = ->(n) do
            text = localized(n)
            @style.scheme.name_form.org_upcase ? text.upcase : text
          end
          name = Array(contributor.organization&.name)
            .map(&shown).join(list_separator)
          abbrev = localized(contributor.organization&.abbreviation)
          base = name.empty? || abbrev.empty? ? name : "#{name} (#{abbrev})"
          units = resolved_unit_names(contributor)
          return base if units.empty?

          formatted = units.map do |u|
            @style.scheme.name_form.org_upcase ? u.upcase : u
          end.join(list_separator)
          base.empty? ? formatted : "#{base}#{list_separator}#{formatted}"
        end

        # Resolve subdivision unit references through the org-units register at
        # the document's publication date (relaton/relaton#680), falling back to
        # the subdivision's cached name when unresolved. Inactive when no
        # unit_resolver is supplied, so existing rendering is unchanged.
        def resolved_unit_names(contributor)
          return [] unless @unit_resolver

          subs = Array(contributor.organization&.subdivision)
          return [] unless subs.any?(&:unit_ref)

          at = document_date
          subs.filter_map do |sub|
            resolve_unit_name(sub, at: at)
          end.reject(&:empty?)
        end

        def resolve_unit_name(subdivision, at: document_date)
          if @unit_resolver && subdivision.unit_ref
            resolved = begin
              @unit_resolver.name_at(subdivision.unit_ref, at: at,
                                                           language: @i18n.lang)
            rescue StandardError
              nil
            end
            return resolved unless resolved.to_s.empty?
          end
          Array(subdivision.name).map { |n| localized(n) }
            .reject(&:empty?).first
        end

        def document_date
          dates = Array(@model.date)
          return nil if dates.empty?

          chosen = %w[published updated created].filter_map do |type|
            dates.find { |d| d.type == type }
          end.first || dates.first
          raw = chosen.at || chosen.from
          raw&.to_s
        end

        def item_kind
          @kind || @style.kind_for(@model.type)
        end

        def person_completename(person)
          localized(person.name&.completename)
        end

        def person_surname(person)
          localized(person.name&.surname)
        end

        def person_given(person)
          parts = Array(person.name&.forename).map do |f|
            content = localized(f)
            next content unless content.empty?
            next reinitials(f.initial.to_s) unless f.initial.to_s.empty?

            ""
          end.reject(&:empty?)
          sep = @style.scheme.name_form.initials_separator.to_s
          return reinitials(localized(person.name&.formatted_initials)) if
            parts.empty?
          return given_with_first_full(parts, sep) if initials?

          parts.join(" ")
        end

        # The document-history name form: the first forename cites in
        # full, the rest as initials ("Milena S.")
        def given_with_first_full(parts, sep)
          initials = parts.map { |p| initial(p) }
          return initials.join(sep) unless
            @style.scheme.name_form.subsequent_initials

          rest = parts.drop(1).map { |p| initial(p) }.join(sep)
          rest.empty? ? parts.first : "#{parts.first}#{sep}#{rest}"
        end

        # Declared initials are a list in string form; tokenize and rejoin
        # per the style's initialsPeriod and initialsSeparator.
        def reinitials(raw)
          sep = @style.scheme.name_form.initials_separator.to_s
          dots = @style.scheme.name_form.initials_period
          raw.strip.split(/(?<=\.)(?!-)\s*|\s+/).reject(&:empty?).map do |tok|
            if dots
              tok.end_with?(".") ? tok : "#{tok}."
            else
              tok.delete(".")
            end
          end.join(sep)
        end

        def initial(name)
          @style.scheme.name_form.initials_period ? "#{name[0]}." : name[0]
        end

        def initials?
          @style.scheme.name_form.initials
        end

        def join_names(names)
          # A style with no join word renders a plain serial list,
          # separated per the profile (", " in the Latin packs, the JIS
          # 読点 "，" in the Japanese one)
          sep = list_separator
          if @i18n.label("and").empty? && names.size > 1
            return names.join(sep)
          end

          oxford = @i18n.label("oxford_comma")
          if serial_list? && names.size > 1 && !oxford.empty?
            return "#{names[0..-2].join(sep)}#{oxford} " \
              "#{@i18n.label('and')} #{names.last}"
          end

          case names.size
          when 0 then ""
          when 1 then names.first
          when 2 then names.join(" #{@i18n.label('and')} ")
          else
            "#{names[0..-2].join(sep)}#{oxford} " \
            "#{@i18n.label('and')} #{names.last}"
          end
        end

        # A list's separator as the profile declares it — the comma and
        # the space that follows a separator: ", " in the Latin packs,
        # "，" in the JIS one
        def list_separator
          @i18n.punctuation.serial_separator
        end

        # Serial list style: the oxford comma appears at every gap of a
        # name list, including between two names
        def serial_list?
          @style.scheme.name_form.list_style == "serial"
        end
      end
    end
  end
end
