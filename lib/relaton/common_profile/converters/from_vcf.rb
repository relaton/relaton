# frozen_string_literal: true

require "fileutils"

module Relaton
  module CommonProfile
    module Converters
      # Writes one {Organization} document per vCard of a vCard 4.0 file, as
      # the SDOs state their own records (relaton/data-sdo-metadata).
      #
      # The identifier of a document is minted from the card, because a vCard
      # states no identifier of its own that a profile can carry: the slug of
      # the organization is the part of the card's UID before + -vcard-+ ,
      # which is the body's own abbreviation in lower case (iso, iec, itu-t),
      # and the abbreviation the card's ORG states where the UID states none.
      # The identifier is +https://relaton.org/orgs/+
      # <slug>: the organizational register of relaton states the parent of a
      # unit as exactly that identifier (a unit of ITU-T states
      # https://relaton.org/orgs/itu-t), so a document minted any other way
      # would state an organization nothing refers to.
      #
      # The name of the information entry is the card's FN, which is the name
      # the organization presents itself by, localized where the language of a
      # name is known ({NAME_LANGUAGES}); a name whose language is not
      # evident is written as a plain string, whose locale the profile reads
      # as unstated. The abbreviation is the first component of ORG, which is
      # the body's short form. The address, the telephone number, the email
      # address and the website are the contacts of the information entry,
      # because the card dates them: the validity of the entry is the interval
      # from DTSTART to DTEND.
      #
      # A card states two properties no member of the profile states: FAX,
      # which the profile has no contact class for, and CATEGORIES, which is
      # the application's own classification of the card -- the kind the
      # profile states is the type of the information entry, standards-body.
      # Both are counted and reported.
      class FromVcf
        # The prefix of the identifier of every organization document, which
        # the organizational register of relaton refers to
        UID_PREFIX = "https://relaton.org/orgs/"

        # The identifier of the address profile a vCard address conforms to:
        # the structure of the ADR property of RFC 6350
        ADR_PROFILE_ID = "https://www.rfc-editor.org/rfc/rfc6350#ADR"

        # The OrganizationType of the profile every SDO record is: a body
        # that develops and publishes standards
        ORGANIZATION_TYPE = "standards-body"

        # The file a document is written to inside the directory of its
        # organization
        DOCUMENT = "main.jsonld"

        # The properties of a card the profile states no member for, by the
        # kind of fact each holds: the fax number, which the profile has no
        # contact class for, and the categories, which are the application's
        # own classification of the card -- the kind the profile states is the
        # type of the information entry. A conversion counts them.
        SET_ASIDE = { "FAX" => "fax numbers",
                      "CATEGORIES" => "category lists" }.freeze

        # The language of each name the SDOs' vCards state, by the name
        # itself. A name is listed here only where its language is evident
        # from what the name says; the names the cards state in a language
        # they do not identify by their script, and any name added to the
        # cards later, are left out and written with their locale unstated.
        NAME_LANGUAGES = {
          "International Organization for Standardization" => "en",
          "Organisation internationale de normalisation" => "fr",
          "International Electrotechnical Commission" => "en",
          "Commission électrotechnique internationale" => "fr",
          "International Telecommunication Union" => "en",
          "International Telecommunication Union - " \
          "Telecommunication Standardization Sector" => "en",
          "Union internationale des télécommunications" => "fr",
          "Union internationale des télécommunications - Secteur de la " \
          "normalisation des télécommunications" => "fr",
          "Международный союз электросвязи" => "ru",
          "Международный союз электросвязи - " \
          "Сектор стандартизации электросвязи" => "ru",
          "联合国国际电信联盟" => "zh",
          "联合国国际电信联盟电信标准化部门" => "zh",
          "الاتحاد الدولي للاتصالات" => "ar",
          "الاتحاد الدولي للاتصالات - قطاع تقييس الاتصالات" => "ar",
          "Unión Internacional de Telecomunicaciones" => "es",
          "Unión Internacional de Telecomunicaciones - " \
          "Sector de Normalización de las Telecomunicaciones" => "es",
          "European Telecommunications Standards Institute" => "en",
          "Institut européen des normes de télécommunication" => "fr",
          "Institute of Electrical and Electronics Engineers" => "en",
          "Institute of Electrical and Electronics Engineers," \
          "Incorporated" => "en",
          "International Commission on Illumination" => "en",
          "OASIS Open" => "en",
          "Organization for the Advancement of Structured Information " \
          "Standards" => "en",
          "The Calendaring and Scheduling Consortium" => "en",
          "3rd Generation Partnership Project" => "en",
          "SAE International" => "en",
          "Society of Automotive Engineers" => "en",
          "ASTM International" => "en",
          "American Society for Testing and Materials" => "en",
        }.freeze

        class << self
          #
          # Writes one organization document per organization of a file
          #
          # @param input [String] the vCard file
          # @param out [String] the directory to write into
          # @return [Report]
          def convert(input, out)
            new.convert(input, out)
          end
        end

        #
        # Writes one organization document per organization of a file: the
        # cards of one organization are the information entries of its
        # document, the latest period first
        #
        # @param input [String] the vCard file
        # @param out [String] the directory to write into
        # @return [Report]
        def convert(input, out)
          report = Report.new
          by_organization(input).each do |slug, cards|
            if slug.empty?
              next report.set_aside!("cards stating no identifier",
                                     cards.length)
            end

            write(organization_of(eras_of(cards), report), out, slug, report)
          end
          report
        end

        private

        # The cards of a file by the organization each states
        #
        # @param input [String]
        # @return [Hash{String => Array<VCard::Record>}]
        def by_organization(input)
          VCard.read(input).group_by { |card| slug_of(card) }
        end

        # The cards of one organization by the period each states, the latest
        # first
        #
        # @param cards [Array<VCard::Record>]
        # @return [Array<VCard::Record>]
        def eras_of(cards)
          cards.sort_by { |card| card.value("DTSTART").to_s }.reverse
        end

        # Writes the document of the cards of one organization: a body states
        # one card per period of its presentation, and each card is one
        # information entry of the document, the latest period first
        #
        # @param cards [Array<VCard::Record>] the cards of one organization,
        #   the latest period first
        # @param report [Report]
        # @return [Organization]
        def organization_of(cards, report)
          entries = cards.each_with_index.filter_map do |card, index|
            information_of(card, report, latest: index.zero?)
          end
          Organization.new(
            uid: UID_PREFIX + slug_of(cards.first),
            information: entries,
            sources: cards.filter_map { |card| source_of(card) }.uniq,
          )
        end

        # The slug of the organization a card states
        #
        # @param card [VCard::Record]
        # @return [String]
        def slug_of(card)
          uid = card.value("UID").to_s.sub(/-vcard-\d{4}-\d{4}\z/, "")
          return uid.downcase unless uid.empty?

          card.components("ORG").first.to_s.downcase
        end

        # The information entry of a card: the names it presents itself by,
        # its abbreviation, the contacts the card states and the interval the
        # card dates them in. A card that states no name states no entry.
        #
        # @param card [VCard::Record]
        # @param report [Report]
        # @return [OrganizationalInformation, nil]
        def information_of(card, report, latest: false)
          name = name_of(card)
          return nil unless name

          OrganizationalInformation.new(
            name: name,
            abbreviation: abbreviation_of(card),
            type: ORGANIZATION_TYPE,
            logo: logo_of(card),
            contacts: contacts_of(card, report),
            validity: validity_of(card, report, latest: latest),
          )
        end

        # The name of the information entry: the names of FN, or the names of
        # ORG where the card states no FN, localized where the language of a
        # name is known
        #
        # @param card [VCard::Record]
        # @return [LocalizedText, nil]
        def name_of(card)
          values = card.components("FN")
          values = card.components("ORG").drop(1) if values.empty?
          values = card.components("ORG") if values.empty? && card["ORG"]
          localized_text(values)
        end

        # The abbreviation of the information entry: the first component of
        # ORG, which is the short form the body states itself by
        #
        # @param card [VCard::Record]
        # @return [LocalizedText, nil]
        def abbreviation_of(card)
          localized_text(card.components("ORG").first(1))
        end

        # The texts of a list of values as one localized text, each value in
        # the language it is written in where that is known, and as a plain
        # string where it is not
        #
        # @param values [Array<String>]
        # @return [LocalizedText, nil]
        def localized_text(values)
          strings = values.map { |value| localized_string(value) }
          LocalizedText.cast(strings) if strings.any?
        end

        # One value as a localized string: in the language it is written in
        # where that is known, and as a plain string where it is not
        #
        # @param value [String]
        # @return [LocalizedString]
        def localized_string(value)
          language = NAME_LANGUAGES[value]
          return LocalizedString.new(value: value) unless language

          LocalizedString.new(value: value, language: language)
        end

        # The logos of the information entry, each by its URI, with the media
        # type where the card states one
        #
        # @param card [VCard::Record]
        # @return [Array<Image>]
        def logo_of(card)
          card.all("LOGO").filter_map do |property|
            next nil if property.value.to_s.empty?

            media_type = property.param("MEDIATYPE").first
            Image.new(uri: property.value, media_type: media_type)
          end
        end

        # The contacts of the information entry, in the order the card states
        # them: the address, the telephone numbers, the email addresses and
        # the website. A fax number is not a contact the profile states.
        #
        # @param card [VCard::Record]
        # @param report [Report]
        # @return [Array<Contact>]
        def contacts_of(card, report)
          contacts = []
          card.properties.each do |property|
            contact = contact_of(property, report)
            contacts << contact if contact
          end
          contacts
        end

        # One property of a card as a contact of the information entry, or nil
        # where the property states no contact the profile carries
        #
        # @param property [VCard::Record::Property]
        # @param report [Report]
        # @return [Contact, nil]
        def contact_of(property, report)
          case property.name
          when "ADR" then address_of(property)
          when "TEL" then phone_of(property)
          when "EMAIL" then email_of(property)
          when "URL" then website_of(property)
          else set_aside_property(property, report)
          end
        end

        # Counts a property that states a fact the profile states no member
        # for, where it states one, and states no contact
        #
        # @param property [VCard::Record::Property]
        # @param report [Report]
        # @return [nil]
        def set_aside_property(property, report)
          kind = SET_ASIDE[property.name]
          report.set_aside!(kind) if kind
          nil
        end

        # The address of a card as a locating address of the profile: the
        # address is the components of ADR joined in the order RFC 6350
        # states them, with the components the card leaves out left out
        #
        # @param property [VCard::Record::Property]
        # @return [LocatingAddress]
        def address_of(property)
          LocatingAddress.new(
            profile_id: ADR_PROFILE_ID,
            address: property.components.reject(&:empty?).join(", "),
          )
        end

        # The telephone number of a card as a tel URI of RFC 3966: a value
        # the card writes as a URI is kept as it is, and a number the card
        # writes as it is printed loses the spaces that separate its groups,
        # which a tel URI does not carry
        #
        # @param property [VCard::Record::Property]
        # @return [PhoneNumber]
        def phone_of(property)
          number = property.value.to_s
          number = "tel:#{number.delete(' ')}" unless number.start_with?("tel:")
          PhoneNumber.new(number: number)
        end

        # The email address of a card as a mailto URI of RFC 6068
        #
        # @param property [VCard::Record::Property]
        # @return [Email]
        def email_of(property)
          address = property.value.to_s
          address = "mailto:#{address}" unless address.start_with?("mailto:")
          Email.new(email: address)
        end

        # The website of a card
        #
        # @param property [VCard::Record::Property]
        # @return [Website]
        def website_of(property)
          Website.new(uri: property.value)
        end

        # The validity of the information entry: the interval from DTSTART to
        # DTEND, at the precision of a date. The entry of the latest card of
        # an organization states no end, for its DTEND dates the snapshot the
        # card was written for and not the organization. An entry whose card
        # states no DTSTART applies at present, and states no validity.
        #
        # @param card [VCard::Record]
        # @param report [Report]
        # @return [Validity, nil]
        def validity_of(card, report, latest: false)
          from = date_of(card.value("DTSTART"))
          to = date_of(card.value("DTEND"))
          if latest && to
            report.set_aside!("snapshot ends of the latest cards")
            to = nil
          end
          report.set_aside!("undated ends of validity") if to && !from
          return nil unless from

          Validity.new(valid_from: from, valid_to: to)
        end

        # The date part of a value of DTSTART or DTEND, at the precision the
        # card states it
        #
        # @param value [String, nil]
        # @return [String, nil]
        def date_of(value)
          match = /\A(\d{4})-?(\d{2})-?(\d{2})/.match(value.to_s)
          match&.captures&.join("-")
        end

        # The provenance of a document: the source the card states it was read
        # from, as the feed, and the website of the organization as the page.
        # A vCard states no time it was fetched at, so the entry states none.
        #
        # @param card [VCard::Record]
        # @return [Source, nil]
        def source_of(card)
          feed = card.value("SOURCE")
          return nil unless feed || card.value("URL")

          Source.new(feed: feed, page: card.value("URL"))
        end

        # Writes one document into the directory of its organization
        #
        # @param organization [Organization]
        # @param out [String]
        # @param slug [String]
        # @param report [Report]
        # @return [String] the path written
        def write(organization, out, slug, report)
          dir = File.join(out, slug)
          path = File.join(dir, DOCUMENT)
          FileUtils.mkdir_p(dir)
          File.write(path, organization.to_json(pretty: true),
                     encoding: "UTF-8")
          report.written!(path)
        end
      end
    end
  end
end
