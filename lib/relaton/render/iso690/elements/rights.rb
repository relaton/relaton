# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Rights metadata (ISO 690 clause 7.15): the copyright date and
        # owner ("© 2005 PEN American Center"), then the licence
        # ("License: CC BY 4.0")
        class Rights < Element
          def present?
            !render.empty?
          end

          def render
            [copyright, licenses].reject(&:empty?).join(". ")
          end

          private

          def copyright
            entry = Array(@model.copyright).first or return ""
            years = [entry.from, entry.to].compact.map(&:to_s)
                         .reject(&:empty?).uniq
            return "" if years.empty? && owners(entry).empty?

            year = years.size > 1 ? years.join(@i18n.label("date_range")) : years.first
            ["© #{year}".strip, owners(entry)].reject(&:empty?).join(" ")
          end

          def owners(entry)
            Array(entry.owner).filter_map do |owner|
              if owner.organization
                Array(owner.organization.name).map { |n| localized(n) }.join(", ")
              else
                completename(owner.person)
              end
            end.reject(&:empty?).join("; ")
          end

          def completename(person)
            return "" unless person&.name

            localized(person.name.completename).then do |name|
              name.empty? ? Array(person.name.forename).map { |f| localized(f) }
                .prepend(localized(person.name.surname)).compact.join(", ") : name
            end
          end

          def licenses
            list = Array(@model.license).map(&:to_s)
                         .reject { |licence| licence.strip.empty? }
            return "" if list.empty?

            "#{@i18n.label('license')}: #{list.join(', ')}"
          end
        end
      end
    end
  end
end
