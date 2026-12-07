# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Relationships (ISO 690 clause 7.14): the related resource as an
        # embedded reference behind its relation label ("Translated from:
        # LAOZI. Tao Te Ching."). The host of a component part is the
        # relation its own element renders, so it is not repeated here.
        class Relation < Element
          HOST_KINDS = %w[component_part serial_part webdoc dataset social
                          unpublished].freeze

          def present?
            !relations.empty?
          end

          def render
            relations.map { |r| entry(r) }.compact.join(" ")
          end

          private

          def relations
            @relations ||= Array(@model.relation).reject do |r|
              r.type.nil? ||
                (HOST_KINDS.include?(item_kind) &&
                 ComponentPart::HOST_RELATION_TYPES.include?(r.type))
            end
          end

          def entry(relation)
            description = Array(relation.description).map { |d| localized(d) }
                             .join(" ").strip
            reference = reference_for(relation.bibitem)
            return nil if description.empty? && reference.empty?

            label = description.empty? ? label_for(relation.type) : description
            reference.empty? ? label : "#{label}: #{reference}"
          end

          # The relation's label as the language pack gives it; a type it
          # does not name reads as words ("translatedFrom" → "Translated
          # from")
          def label_for(type)
            key = "relation_#{type}"
            label = @i18n.label(key)
            return label unless label == key

            type.to_s.gsub(/([A-Z])/) { " #{Regexp.last_match(1).downcase}" }
                 .sub(/\A[a-z]/) { |c| c.upcase }
          end

          # The related resource as a reference in its own right, its own
          # relationships left out (a chain never runs twice)
          def reference_for(bibitem)
            return "" if bibitem.nil?

            kind = @style.kind_for(bibitem.type)
            template = @style.template_for(kind)
                           .gsub(/\{\{\s*relation\s*\}\}\.?\s*/, "")
            ::Relaton::Render::Iso690::Template.new(template, i18n: @i18n).evaluate(
              Fields.new(bibitem, style: @style, i18n: @i18n,
                         elements: @elements).to_h,
            )
          end
        end
      end
    end
  end
end
