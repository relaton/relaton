# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      module Elements
        # The host item of a component part (ISO 690:2021 8.3, 8.4, 8.14).
        # A monograph's part opens its host with "In:", names the host's
        # creator, then the host title ("In: Kathleen KELLER (ed.).
        # Encyclopedia of Obesity"); a serial's part names the host serial
        # with no "In:" (the 8.4 table has none). Host data comes from the
        # typed partOf/includedIn relation.
        class ComponentPart < Element
          HOST_RELATION_TYPES = %w[partOf includedIn].freeze
          IN_LEAD_KINDS = %w[component_part webdoc].freeze

          class << self
            def host_of(model)
              Array(model.relation).find do |r|
                HOST_RELATION_TYPES.include?(r.type)
              end&.bibitem
            end
          end

          def present?
            !host_title_text.empty?
          end

          def render
            return "" if host_title_text.empty?

            "#{lead}#{host_creator}#{host_title}"
          end

          private

          def lead
            return "" unless IN_LEAD_KINDS.include?(item_kind)

            label = @i18n.label("in")
            # The label carries its own punctuation; the space after a
            # separator is the profile's ("In: " in Latin, none after the
            # fullwidth colon of a CJK pack)
            label.empty? ? "" : "#{label}#{@i18n.punctuation.separator_space}"
          end

          def relation
            Array(@model.relation).find do |r|
              HOST_RELATION_TYPES.include?(r.type)
            end
          end

          def host
            @host ||= self.class.host_of(@model)
          end

          def host_title_text
            return localized(relation&.description) if host.nil?

            titles_in_lang(host.title).map { |t| localized(t) }
              .join(" ").strip
          end

          def host_title
            "#{@style.templates.title_open}#{host_title_text}" \
              "#{@style.templates.title_close}"
          end

          # 8.3: the host item's creator, in the style's name form with
          # its editor marker, closes with the sentence period before
          # the host title
          def host_creator
            return "" if host.nil?

            creator = Elements.build(:creator, host, style: @style,
                                                  i18n: @i18n, short: @short,
                                                  elements: @elements)
            return "" unless creator&.present?

            "#{creator.names_text}#{creator.role_marker}. "
          end

          # ISO 690 clause 7.2 host editors: the first name inverted
          # (surname, initials), subsequent names in direct order, all in
          # mixed case
          def host_person_name(contributor, first:)
            person = contributor.person or return ""

            surname = person_surname(person)
            given = person_given(person)
            if first
              [surname, given].reject(&:empty?).join(list_separator)
            else
              [given, surname].reject(&:empty?).join(" ")
            end
          end
        end
      end
    end
  end
end
