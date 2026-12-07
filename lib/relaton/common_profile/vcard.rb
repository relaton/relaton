# frozen_string_literal: true

module Relaton
  module CommonProfile
    # A reader of vCard 4.0 (RFC 6350), the format the Common Profile
    # succeeds: it reads the file an SDO publishes its own record as and
    # yields one {Record} per vCard the file holds. The reader keeps what a
    # conversion into the profile needs of the format -- the properties of a
    # card in the order the card states them, with the parameters of each
    # property and its value split into the components its structure has --
    # and states nothing about the vocabulary of vCard itself.
    #
    #   Relaton::CommonProfile::VCard.read("input.vcf")
    #   Relaton::CommonProfile::VCard.parse(text).first["FN"].components
    #
    # A content line is unfolded as RFC 6350 section 3.2 states: a line that
    # begins with a space or a horizontal tab continues the line before it.
    # No gem of the bundle reads vCard, and the profile needs one reader of
    # the SDOs' own files, so the reader lives here.
    class VCard
      autoload :Record, "relaton/common_profile/vcard/record"

      class << self
        #
        # The vCards a file holds, in the order the file states them
        #
        # @param path [String] the vCard file
        # @return [Array<Record>]
        def read(path)
          parse(File.read(path, encoding: "UTF-8"))
        end

        #
        # The vCards a text holds, in the order the text states them
        #
        # @param text [String] the vCard file as a text
        # @return [Array<Record>]
        def parse(text)
          cards = []
          card = nil
          unfold(text).each { |line| card = read_line(line, cards, card) }
          cards
        end

        #
        # The components of a property value: the several names of an ORG, the
        # several address components of an ADR, the several values of any
        # multi-valued property. A component is unescaped as RFC 6350
        # section 3.4 states, so a separator the value escapes stays inside
        # the component it belongs to.
        #
        # @param value [String, nil]
        # @return [Array<String>]
        def components(value)
          return [] unless value

          split_at(value, ";").map { |component| unescape(component).strip }
        end

        private

        # Reads one content line: a BEGIN line opens a card, an END line
        # closes the card that is open, and any other line is a property of
        # the card that is open. Returns the card that is open after the line.
        #
        # @param line [String]
        # @param cards [Array<Record>]
        # @param card [Array<Record::Property>, nil]
        # @return [Array<Record::Property>, nil]
        def read_line(line, cards, card)
          property = property(line)
          return [] if boundary?(property, "BEGIN")

          return closed(cards, card) if boundary?(property, "END")

          card << property if card
          card
        end

        # Closes the card that is open, where one is
        #
        # @param cards [Array<Record>]
        # @param card [Array<Record::Property>, nil]
        # @return [nil]
        def closed(cards, card)
          cards << Record.new(card) if card
          nil
        end

        # Whether a content line is the BEGIN or the END of a vCard
        #
        # @param property [Record::Property]
        # @param name [String]
        # @return [Boolean]
        def boundary?(property, name)
          property.name == name && property.value.casecmp?("VCARD")
        end

        # One content line as a property of a card
        #
        # @param line [String]
        # @return [Record::Property]
        def property(line)
          name, params, value = parse_line(line)
          Record::Property.new(name: name.upcase, params: params, value: value,
                               components: components(value))
        end

        # One content line as its three parts: the name of the property, its
        # parameters and its value. The colon that separates the parameters
        # from the value is the first one outside a quoted parameter value,
        # as RFC 6350 section 3.3 states.
        #
        # @param line [String]
        # @return [Array(String, Hash{String => Array<String>}, String)]
        def parse_line(line)
          name_and_params, *value = split_at(line, ":")
          name, *params = split_at(name_and_params, ";")
          [name.strip, parse_params(params), value.join(":").strip]
        end

        # The parameters of a property, each with the values it states
        #
        # @param params [Array<String>]
        # @return [Hash{String => Array<String>}]
        def parse_params(params)
          params.each_with_object({}) do |param, parsed|
            key, value = param.split("=", 2)
            next unless value

            values = value.split(",").map { |each| unquote(each) }
            parsed[key.strip.upcase] = values
          end
        end

        # The parts of a text at a separator, leaving out the separators a
        # backslash escapes and those a quoted string holds
        #
        # @param text [String, nil]
        # @param separator [String]
        # @return [Array<String>]
        def split_at(text, separator)
          parts = [+""]
          quoted = false
          escaped = false
          text.to_s.each_char do |char|
            held = quoted || escaped
            quoted, escaped = scan_after(char, quoted, escaped)
            char == separator && !held ? parts << +"" : parts.last << char
          end
          parts
        end

        # The quoting and the escaping a character leaves a scan in: a
        # backslash escapes the character after it, and a quote opens or
        # closes a quoted string
        #
        # @param char [String]
        # @param quoted [Boolean]
        # @param escaped [Boolean]
        # @return [Array(Boolean, Boolean)]
        def scan_after(char, quoted, escaped)
          return [quoted, false] if escaped
          return [quoted, true] if char == "\\"
          return [!quoted, false] if char == '"'

          [quoted, false]
        end

        # The escapes a text states, as the characters they stand for
        #
        # @param text [String]
        # @return [String]
        def unescape(text)
          text.gsub(/\\(.)/) { |escape| escape == "\\n" ? "\n" : escape[1] }
        end

        # A parameter value without the quotes it may be written inside
        #
        # @param value [String]
        # @return [String]
        def unquote(value)
          value.strip.delete_prefix('"').delete_suffix('"')
        end

        # The content lines of a text, with each folded line joined to the
        # line it continues and the empty lines left out
        #
        # @param text [String]
        # @return [Array<String>]
        def unfold(text)
          lines = []
          text.gsub(/\r\n?/, "\n").split("\n").each do |line|
            if lines.any? && line.start_with?(" ", "\t")
              lines.last << line[1..]
            elsif !line.empty?
              lines << line
            end
          end
          lines
        end
      end
    end
  end
end
