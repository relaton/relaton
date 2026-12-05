# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # The designation of a standard (ISO 690:2021 8.11.1): the
        # primary identifier, leading the title; a joint publication
        # shows every primary identifier, separated by "|" (8.11.1.2).
        # Rendered through the identifier element, so a flavor's
        # identifier kinds apply to it.
        class Designation < Element
          def present?
            !identifiers.empty?
          end

          def render
            identifiers.map { |d| identifier_element.render_id(d) }
              .join(" | ")
          end

          private

          def identifiers
            @identifiers ||= identifier_element.designation
          end

          def identifier_element
            @identifier_element ||=
              Elements.resolve(:identifier, @elements)
                &.new(@model, style: @style, i18n: @i18n, kind: @kind,
                      short: @short, elements: @elements)
          end
        end
      end
    end
  end
end
