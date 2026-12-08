# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Medium designation and resource type (ISO 690 clause 7.5): the
        # bracket closes the title it describes ("_Title_ [online]."). The
        # space that joins it to the title is profile data (the
        # `medium-lead-space` punct key): the ISO 690 default is a space,
        # GB/T 7714 writes the 文献类型标识 with none.
        class Medium < Element
          def present?
            !medium.empty?
          end

          def render
            medium
          end

          private

          def medium
            genre = @model.medium&.genre.to_s
            # the designation keeps the case it is given in ("[online]",
            # "[PDF]", "[dataset]")
            lead = @i18n.punct_fetch("medium-lead-space", " ")
            return "#{lead}[#{genre}]" unless genre.empty?

            key = "medium_#{@model.type}"
            label = @i18n.label(key)
            label == key ? "" : "#{lead}#{label}"
          end
        end
      end
    end
  end
end
