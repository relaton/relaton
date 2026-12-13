# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # Subsidiary creators (ISO 690 clause 7.2): the creators beyond
        # the principal ones — translators, adapters, readers — named in
        # the direct order with their role made explicit
        # ("George STUYCK (translator)")
        class Contributor < Element
          PRINCIPAL_ROLES = %w[author editor composer photographer artist
                                illustrator performer publisher authorizer
                                distributor].freeze

          def present?
            !subsidiaries.empty?
          end

          def render
            subsidiaries.map { |c| "#{creator(c).subsequent_name(c)} (#{role(c)})" }
              .join("; ")
          end

          private

          def subsidiaries
            @subsidiaries ||= Array(@model.contributor).select do |c|
              roles(c).any? && (roles(c) - PRINCIPAL_ROLES).any?
            end
          end

          def roles(contributor)
            Array(contributor.role).map { |r| r.is_a?(String) ? r : r.type.to_s }
          end

          def role(contributor)
            type = (roles(contributor) - PRINCIPAL_ROLES).first
            label = @i18n.label("role_#{type}")
            label == "role_#{type}" ? type : label
          end

          def creator(model)
            Elements.build(:creator, model, style: @style, i18n: @i18n,
                                        short: false, elements: @elements,
                                        unit_resolver: @unit_resolver)
          end
        end
      end
    end
  end
end
