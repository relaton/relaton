# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # The cited identifier with the item's status beside it and the
        # list comma ("OGC 05-020r27 (Draft)," / "ISO 712,"): the comma
        # stays with the identifier whichever side of the status it
        # follows
        class Citeid < Element
          def present?
            identifier_element.present?
          end

          def render
            text = identifier_text
            stage = status_element.present? ? status_element.render : ""
            stage.empty? ? "#{text}," : "#{text}#{stage},"
          end

          private

          # A standard is cited by its designation (ISO 690:2021 8.11.1),
          # whatever kind its pack renders it through
          def identifier_text
            return identifier_element.render unless @model.type.to_s == "standard"

            identifier_element.designation
              .map { |d| identifier_element.render_id(d) }.join(" | ")
          end

          def identifier_element
            @identifier_element ||=
              Elements.resolve(:identifier, @elements)
                &.new(@model, style: @style, i18n: @i18n, kind: @kind,
                      short: @short, elements: @elements)
          end

          def status_element
            @status_element ||=
              Status.new(@model, style: @style, i18n: @i18n, kind: @kind,
                                 short: @short)
          end
        end
      end
    end
  end
end
