# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Elements of a component part's host item (ISO 690:2021 8.3, 8.4):
        # where the part's record carries no edition, series, production or
        # date of its own, the host item's stand in
        module HostFallback
          COMPONENT_KINDS = %w[component_part serial_part webdoc].freeze

          private

          def source
            return @model unless COMPONENT_KINDS.include?(item_kind)
            return @model if carries_own?

            ComponentPart.host_of(@model) || @model
          end
        end
      end
    end
  end
end
