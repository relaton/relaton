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

          # The identifiers a standard is designated by (ISO 690:2021
          # 8.11.1): every primary identifier, so that a joint
          # publication shows each of them
          def designation
            return [] unless @model.type.to_s == "standard"

            primary = candidate_identifiers.select(&:primary)
            return candidate_identifiers.first(1) if primary.empty?

            return primary if primary.size == 1

            primary.map { |id| designation_identifier(id) }
          end

          # For a joint publication, an ISO designation takes the
          # language-qualified iso-reference when the record carries one
          # (ISO 11664-4:2008(E) rather than ISO 11664-4:2008).
          def designation_identifier(id)
            return id unless id.type.to_s == "ISO"

            ref = candidate_identifiers.find do |candidate|
              candidate.type.to_s == "iso-reference" &&
                candidate.content.to_s.start_with?(id.content.to_s) &&
                candidate.content.to_s.length > id.content.to_s.length
            end
            ref || id
          end

          # The designation rendered through the pack's identifier kinds
          # (ISO 690:2021 8.11.1.2). render_id runs on implicit self, so
          # a pack may override it at any visibility.
          def designation_text
            designation.map { |d| render_id(d) }.join(" | ")
          end

          private

          def identifiers
            @identifiers ||= cited(candidate_identifiers)
          end

          # A standard's designation leads its title in the standard kind,
          # so the list that follows the date carries only the identifiers
          # that stand beside a designation (7.11: an ISBN, an ISSN, a
          # DOI), never the designation's own alternates or its URN; a
          # pack that renders standards as reports cites the designation
          # in the list, as before
          def cited(candidates)
            return candidates unless @model.type.to_s == "standard"

            return beside_the_designation(candidates) if standard_kind?

            designation
          end

          def standard_kind?
            kind = @kind || @style.kind_for(@model.type)
            kind.to_s == "standard"
          end

          BESIDE_THE_DESIGNATION = /\A(?:IS[A-Z]{2,4}|DOI)\z/.freeze

          def beside_the_designation(candidates)
            candidates.select { |d| BESIDE_THE_DESIGNATION.match?(d.type.to_s) }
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
