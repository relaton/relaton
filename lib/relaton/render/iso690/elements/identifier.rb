# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Standard and persistent identifiers, rendered by kind
        class Identifier < Element
          INTERNAL_TYPES = %w[metanorma metanorma-ordinal metanorma-objid]
            .freeze

          def present?
            !identifiers.empty?
          end

          def render
            return "" if identifiers.empty?

            ids = if @style.templates.identifier_mode == "first"
                    [identifiers.first]
                  else
                    identifiers
                  end
            ids.map { |d| render_id(d) }
              .join(@i18n.punct_fetch("identifier_join", ". "))
          end

          # A flavor's identifier kinds subclass this element and
          # override here
          def render_id(docidentifier)
            IdentifierKinds.render(docidentifier)
          end

          private

          def identifiers
            @identifiers ||= cited(candidate_identifiers)
          end

          def cited(candidates)
            return candidates unless @model.type.to_s == "standard"

            primary = candidates.select(&:primary)
            primary.empty? ? candidates.first(1) : primary
          end

          # Scoped identifiers (anchor, biblio-tag) are pipeline
          # artefacts, not cited identifiers
          def candidate_identifiers
            Array(@model.docidentifier).reject do |d|
              INTERNAL_TYPES.include?(d.type) ||
                !d.scope.to_s.empty? || d.content.to_s.strip.empty?
            end
          end
        end
      end
    end
  end
end
