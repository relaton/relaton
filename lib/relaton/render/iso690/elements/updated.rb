# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Date of update/revision (ISO 690:2021 clause 8 tables: "Date of
        # update/revision", required for online information resources when
        # available). On its own the element cites the date in brackets, as
        # the standard's web examples do ("[online] [2017-04-20]"); nested
        # in the creator date group it reads "(2018 (updated November
        # 2018))").
        class Updated < Element
          def present?
            !raw.empty?
          end

          def render
            "[#{raw}]"
          end

          def nested
            date = value&.to_date
            return "[#{raw}]" unless date

            " (#{label('updated')} #{month(date.month)} #{date.year})"
          rescue ArgumentError, TypeError
            " [#{raw}]"
          end

          private

          def value
            Array(@model.date).find { |x| x.type == "updated" }&.then do |d|
              d.at || d.from || d.to
            end
          end

          def raw
            value.to_s
          end

          def label(key)
            @i18n.label(key)
          end

          def month(num)
            @i18n.label("month_#{num}")
          end
        end
      end
    end
  end
end
