# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # The item's status stage, capitalized: parenthesized beside the
        # identifier ("OGC 05-020r27 (Draft)"), bare for a standard
        # (ISO 690:2021 8.11.1: "Best Current Practice."). Published
        # statuses are not cited, and a numeric stage code is no status
        # to a reader.
        class Status < Element
          def present?
            !stage.empty? &&
              !%w[published retired].include?(stage.downcase)
          end

          def render
            standard_kind? ? stage : " (#{stage})"
          end

          private

          def stage
            raw = @model.status&.stage&.content.to_s
            return "" if raw.empty? || raw.match?(/\A\d/)

            raw.sub(/^\w/) { |c| c.upcase }
          end

          def standard_kind?
            (@kind || @style.kind_for(@model.type)).to_s == "standard"
          end
        end
      end
    end
  end
end
