# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      # Reads a reference string back into the ISO 690 data elements of
      # its resource type: the inverse of rendering. Each element owns the
      # recognition of the form its renderer produces, and the kind's
      # clause 8 order (Grammar) sequences the recognitions — the same
      # declaration that places the elements also reads them. Text no
      # element claims is reported as residual, never dropped.
      class Parser
        DEFAULT_STYLE = Renderer::DEFAULT_STYLE

        # One parsed element: the text as rendered, and its typed value
        Item = Struct.new(:text, :value, keyword_init: true)

        # The elements a reference may cite out of the table's order and
        # still be read: their forms identify themselves
        SECOND_PASS_SLOTS = %i[
          extent identifier location access updated edition series status
          size
        ].freeze

        # The parsed reference: its resource kind, its elements in clause
        # 8 order, and the text no element recognised
        class Result
          attr_reader :kind, :elements, :residual

          def initialize(kind:, elements:, residual:)
            @kind = kind
            @elements = elements
            @residual = residual
          end

          def [](slot)
            @elements[slot.to_sym]
          end

          def include?(slot)
            @elements.key?(slot.to_sym)
          end

          def slots
            @elements.keys
          end

          def text(slot)
            self[slot]&.text
          end

          def value(slot)
            self[slot]&.value
          end

          # The parsed elements as template fields, under the names the
          # template evaluator resolves: rendering them through the same
          # template reproduces the reference string
          def fields
            @elements.to_h do |slot, item|
              [slot.to_s.delete("_").downcase,
               Template::Field[true, item.text]]
            end
          end

          def complete?
            @residual.empty?
          end

          def to_h
            @elements.transform_values(&:value).merge(residual: @residual)
          end
        end

        class << self
          def parse(string, kind: "monograph", style: DEFAULT_STYLE,
                    lang: "en", labels: {})
            new(style: style, lang: lang, labels: labels)
              .parse(string, kind: kind)
          end
        end

        def initialize(style: DEFAULT_STYLE, lang: "en", labels: {})
          @style = Style.load(style)
          @i18n = I18n.load(lang)
          @i18n.overlay_hash!(labels) unless labels.empty?
          @i18n.overlay!(@style.scheme.locale)
        end

        def parse(string, kind:)
          text = string.to_s.strip
          kind = kind.to_s
          elements = {}
          spans = []
          pos = 0
          # A relationship's embedded reference is a reference in its own
          # right, with its own emphasis and numbers: the list closes the
          # reference, so it is claimed before the walk reads anything
          # into it
          claimed = claim_relations(text)
          spans << (claimed[0]...(claimed[0] + claimed[1].length)) if claimed
          Grammar.slots(kind).each do |slot|
            pos = skip_separators(text, pos)
            break if pos >= text.length

            if slot == :relation && claimed
              elements[:relation] = Item.new(text: claimed[1], value: claimed[2])
              pos = claimed[0] + claimed[1].length
              next
            end
            found = recognize(slot, text, pos)
            # the leading elements do not resynchronise: an absent
            # creator or title must not be read out of the elements that
            # follow
            if found.nil? && !%i[creator title].include?(slot) &&
               (ahead = resynchronise(slot, text, pos, spans))
              pos = ahead
              found = recognize(slot, text, pos)
            end
            next if found.nil?

            raw, value = found
            elements[slot] = Item.new(text: raw, value: value)
            spans << (pos...(pos + raw.length))
            pos += raw.length
          end

          # The standard's own examples sometimes cite an element where
          # its table does not place it: read the elements still missing
          # wherever they stand, never claiming text another owns. Only
          # the self-identifying elements take part — an absent creator or
          # title is not read out of the text that follows them.
          Grammar.slots(kind).each do |slot|
            next if elements.key?(slot)
            next unless SECOND_PASS_SLOTS.include?(slot)

            at = find_anywhere(slot, text, spans) or next
            raw, value = recognize(slot, text, at)
            elements[slot] = Item.new(text: raw, value: value)
            spans << (at...(at + raw.length))
          end

          Result.new(kind: kind, elements: elements,
                     residual: gaps(text, spans))
        end

        private

        SEPARATOR = /\A[\s.,;:]+/.freeze

        def skip_separators(text, pos)
          m = SEPARATOR.match(text[pos..]) or return pos
          pos + m[0].length
        end

        def find_anywhere(slot, text, spans)
          positions = [0]
          text.to_enum(:scan, /[.;:]\s+/).each do
            positions << Regexp.last_match.end(0)
          end
          positions.uniq.sort.each do |base|
            at = skip_separators(text, base)
            next if at >= text.length
            next if inside_brackets?(text, at)

            found = recognize(slot, text, at) or next
            span = at...(at + found[0].length)
            next if spans.any? { |s| s.begin < span.end && span.begin < s.end }
            return at
          end
          nil
        end

        # Text inside a bracket belongs to the bracketed element that
        # opens it (a medium, a date of revision, a date of citation)
        def inside_brackets?(text, position)
          before = text[0...position]
          before.count("[") > before.count("]")
        end

        def gaps(text, spans)
          cursor = 0
          parts = []
          spans.sort_by(&:begin).each do |span|
            parts << text[cursor...span.begin] if span.begin > cursor
            cursor = [cursor, span.end].max
          end
          parts << text[cursor..].to_s
          # separators between recognised elements are not residual text
          parts.map(&:strip)
            .map { |part| part.sub(/\A[\s.,;:]+/, "").sub(/[\s.,;:]+\z/, "") }
            .reject { |part| part.empty? || !part.match?(/[[:alnum:]]/) }
            .join(" ")
        end

        def recognize(slot, text, pos)
          rest = text[pos..]
          case slot
          when :creator then creator(rest)
          when :title then title(rest)
          when :component_part then component_part(rest)
          when :medium then medium(rest)
          when :status then status(rest)
          when :edition then edition(rest)
          when :series then series(rest)
          when :production then production(rest)
          when :date then date(rest)
          when :extent then extent(rest)
          when :identifier then identifier(rest)
          when :location then location(rest)
          when :access then access(rest)
          when :updated then updated(rest)
          when :size then size(rest)
          when :rights then rights(rest)
          when :relation then relation(rest)
          end
        end

        # An element may be absent, or text the engine does not model may
        # stand where the table places it: look for the element's form at
        # the next segment boundary
        def resynchronise(slot, text, pos, spans = [])
          offsets = []
          text[pos..].to_enum(:scan, /[.;:]\s+/).each do
            offsets << Regexp.last_match.end(0)
          end
          offsets.uniq.sort.each do |offset|
            at = skip_separators(text, pos + offset)
            next if at >= text.length || inside_brackets?(text, at)
            next if spans.any? { |span| span.begin <= at && at < span.end }

            return at if recognize(slot, text, at)
          end
          nil
        end

        # The relationship list at the end of the reference: the earliest
        # segment boundary where the relation form reads through to the end
        def claim_relations(text)
          return nil unless text.match?(RELATION_LABEL_AT_BOUNDARY)

          positions = [0]
          text.to_enum(:scan, /[.;:]\s+/).each do
            positions << Regexp.last_match.end(0)
          end
          positions.uniq.sort.each do |base|
            next if inside_brackets?(text, base)
            # the leads of other elements are no relation labels: "In:"
            # opens a host, "License:" a licence, "Available from:" a
            # location
            next if text[base..].match?(ELEMENT_LEADS)

            found = recognize(:relation, text, base) or next
            # the list's last period is the template's, not the element's
            return [base, found[0], found[1]] if
              base + found[0].length >= text.rstrip.length - 1
          end
          nil
        end

        RELATION_LABEL_AT_BOUNDARY = /(?:\A|[.;:]\s)[A-Z][^:.\]]{1,60}:\s\S/.freeze
        ELEMENT_LEADS = /\A(?:In|License|Licence|Available from|Available at|At):\s/.freeze

        # ---- element recognisers (the inverse of each renderer) ----

        TITLE_GUARD = /\A(?:In:|Available from:|Available at:|At:|ISBN|ISSN|DOI|https?:\/\/)/.freeze

        # 7.2 creator: the name list before the title's emphasis; with no
        # emphasis, the segment to the first sentence period
        def creator(rest)
          marker = title_open
          unless marker.empty?
            index = rest.index(marker)
            if index
              candidate = strip_separator(rest[0...index].strip)
              return nil unless creator_candidate?(candidate)
              return [candidate, { text: candidate }]
            end
          end
          m = /\A([^.]+?)\.(?=\s|\z)/.match(rest) or return nil
          candidate = strip_separator(m[1].strip)
          return nil unless creator_candidate?(candidate)
          [candidate, { text: candidate }]
        end

        # The separator a template puts after an element is not part of
        # the element; a name's own final period (an initial, "H. W.") or
        # a role marker's ("(ed.)") stands
        def strip_separator(text)
          text = text.strip
          return text unless text.end_with?(".")
          return text.sub(/\.\z/, "") if text.end_with?(").")
          return text if text.match?(/(?:\A|[\s.])[A-Z]\.\z/)

          text[0..-2].rstrip
        end

        def creator_candidate?(text)
          return false if text.empty? || text.match?(TITLE_GUARD)
          return false if text.include?("://")
          true
        end

        # 7.3 title: the first emphasis span; unemphasised, the segment to
        # the first sentence period. A standard's designation leads it
        def title(rest)
          inner, raw = emphasis_span(rest) || unemphasised_segment(rest)
          return nil if raw.nil?
          # a sentence period cited inside the emphasis is not the title's
          inner = inner.sub(/(?<![A-Z])\.\z/, "")
          designation, text = split_designation(inner)
          [raw, { text: inner, designation: designation, title: text }]
        end

        def emphasis_span(rest)
          open = title_open
          close = title_close
          return nil if open.empty? || !rest.start_with?(open)

          index = rest.index(close, open.length) or return nil
          [rest[open.length...index], rest[0, index + close.length]]
        end

        def unemphasised_segment(rest)
          m = /\A([^.]+?)\.(?=\s|\z)/.match(rest) or return nil
          [m[1].strip, m[1].strip]
        end

        DESIGNATION_TOKEN = /\A[A-Z0-9][A-Z0-9\/.:-]*\z/.freeze
        LONE_CAPITAL = /\A[A-Z]\z/.freeze

        # ISO 690:2021 8.11.1: the designation (ISO 9001:2015, ISO/IEC TS
        # 31035-2:2014, a joint "X 1:2020 | Z 1:2020") leads the title
        # inside its emphasis
        def split_designation(inner)
          tokens = inner.split(" ")
          taken = []
          numeric = false
          tokens.each do |token|
            break unless DESIGNATION_TOKEN.match?(token)
            # a lone capital after the number opens the title ("A title")
            break if numeric && LONE_CAPITAL.match?(token)
            taken << token
            numeric ||= token.match?(/\d/)
          end
          return [nil, inner] unless numeric

          [taken.join(" ").sub(/:\z/, ""), tokens.drop(taken.length).join(" ")]
        end

        ROLE_MARKER = /\((?:ed|eds|trans|inventor|inventors|comp|comps)\.?\)\z/i

        # 7.4 the host item: "In:" + host creator + host title; a serial
        # part names the host serial with no "In:"
        def component_part(rest)
          label = @i18n.label("in")
          has_label = !label.empty? && rest.match?(/\A#{Regexp.escape(label)}\s*/)
          lead = has_label ? "#{label} " : ""
          body = strip_label(rest, label)
          return nil if body.empty? || body.match?(/\A[\d\[]/)
          return nil if body.match?(TITLE_GUARD)

          unless title_open.empty?
            index = body.index(title_open)
            if index
              host_creator = strip_separator(body[0...index].strip)
              host_creator = nil if host_creator.empty?
              span = emphasis_span(body[index..]) or return nil
              inner, raw = span
              full = lead + body[0, index] + raw
              return [full, { text: full, host_creator: host_creator,
                              host_title: inner }]
            end
          end
          # unemphasised: a host creator's segment (a role marker or an
          # inverted name list), then the host title's
          segments = body.split(/(?<=[)\w])\.\s+/)
          host_creator = nil
          if segments.size > 1 && host_creator_segment?(segments.first)
            host_creator = segments.shift
          end
          host = segments.shift.to_s
          # a host names an information resource: never a bracket's
          # content or a written date
          return nil unless host_title?(host)
          full = "#{lead}#{[host_creator, host].compact.join('. ')}"
          [full, { text: full, host_creator: host_creator,
                   host_title: host }]
        end

        def host_title?(text)
          shown = text.sub(/\.\z/, "")
          !shown.empty? && !shown.match?(/\]\z/) &&
            !shown.match?(/\A\d{1,2}\s+[A-Z][a-z]+\s+\d{4}\z/) &&
            !shown.match?(/\A[A-Z][a-z]+\s+\d{1,2},\s*\d{4}\z/)
        end

        def host_creator_segment?(text)
          return true if text.match?(ROLE_MARKER)
          return true if text.include?(",")
          # an organisation creator in caps ("INTERNATIONAL ORGANIZATION")
          text.match?(/\A[^a-z]{3,}\z/) && text.include?(" ")
        end

        def strip_label(rest, label)
          return rest if label.empty?

          rest.sub(/\A#{Regexp.escape(label)}\s*/, "")
        end

        # 7.5 medium: "[online]", "[PDF]" — never a date or the viewed
        # bracket
        def medium(rest)
          m = /\A\[([^\[\]]+)\]/.match(rest) or return nil
          inner = m[1]
          return nil if inner.match?(/\A\d/) || viewed_label?(inner)
          [m[0], { text: m[0], genre: inner }]
        end

        def viewed_label?(text)
          %w[viewed accessed consulted].any? do |key|
            label = @i18n.label(key)
            !label.empty? && text.downcase.start_with?(label.downcase)
          end
        end

        # 8.11.1 status: the category after the title, all caps or a
        # capitalised phrase, closing with its period
        def status(rest)
          m = /\A((?:[A-Z]{2,})(?:\s+[A-Z]{2,})*|[A-Z][a-z]+(?:\s+[A-Z][a-z]+)+)\.(?=\s|\z)/
            .match(rest) or return nil
          [m[1], { text: m[1] }]
        end

        # 7.6 edition: "4th ed.", "edition 4", "Version 4.2.0", "第1版"
        def edition(rest)
          m = /\A(\d+)(?:st|nd|rd|th)\s+ed\./.match(rest) ||
            /\Aedition\s+(\d+)/i.match(rest) ||
            /\A(\d+)版/.match(rest)
          return [m[0], { text: m[0], number: m[1] }] if m

          m = /\AVersion\s+([\d.]+)/i.match(rest)
          m ? [m[0], { text: m[0], version: m[1] }] : nil
        end

        # 7.10 series: an emphasis span with its number after it
        def series(rest)
          found = emphasis_span(rest) or return nil
          inner, raw = found
          number = nil
          label = @i18n.label("series_no")
          tail = rest[raw.length..].to_s
          m = /\A,\s*(?:#{Regexp.escape(label)}\s*)?([^.,;\s]+)/.match(tail)
          if m
            raw += m[0]
            number = m[1]
          end
          [raw, { text: raw, title: inner, number: number }]
        end

        # 7.8 production: "Place: Publisher"; with no place, the
        # publisher alone before the date. A location label or a bracket
        # is not a place; the publisher ends where the date begins, be it
        # a year or a written date
        def production(rest)
          m = /\A([^:.;\[]+):\s*([^;]+?)(?=#{DATE_START}|\.(?:\s|\z)|\z)/
            .match(rest)
          if m
            place = m[1].strip
            publisher = m[2].strip
            return nil if place.match?(location_label_pattern)
            return nil if m[0].include?("://")
            return [m[0], { text: m[0].strip, place: place,
                            publisher: publisher }]
          end
          m = /\A([^,.;\[]+?)(?=,\s*\d{4})/.match(rest) or return nil
          return nil if m[1].match?(location_label_pattern)
          # a written date is no publisher ("September 3, 2022")
          return nil if m[1].match?(WRITTEN_DATE_DAY_FIRST) ||
                        m[1].match?(/\A[A-Z][a-z]+\s+\d{1,2}\z/)
          [m[1], { text: m[1], place: nil, publisher: m[1] }]
        end

        # What follows the publisher: a year, or a written date ("15
        # December 1999", "June 22, 2019")
        DATE_START = /,\s*(?:\d{4}|\d{1,2}\s+[A-Z][a-z]+|[A-Z][a-z]+\s+\d{1,2},\s*\d{4})/
          .freeze

        def location_label_pattern
          labels = [@i18n.label("available_from"), @i18n.label("at_url"),
                    @i18n.label("in"), @i18n.label("license")]
            .reject(&:empty?).map { |label| Regexp.escape(label.sub(/:\z/, "")) }
          /\A(?:#{labels.join("|")})\z/i
        end

        # 7.7 date: a year, a full ISO date, a written date ("15 December
        # 1999", "June 22, 2019"), or a range (closed or open)
        def date(rest)
          # a date closing a bracket is the bracket's own ("[viewed …]")
          return nil if bracketed_date?(rest)

          m = /\A(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?(?:([–-])(\d{4})?)?/
            .match(rest)
          if m
            after = rest[m[0].length]
            return nil if after && after.match?(/\d/)

            value = { text: m[0], year: m[1] }
            value[:month] = m[2] if m[2]
            value[:day] = m[3] if m[3]
            if m[4]
              value[:open] = true
              value[:to] = m[5] if m[5]
            end
            return [m[0], value]
          end
          written_date(rest)
        end

        WRITTEN_DATE_DAY_FIRST = /\A(\d{1,2})\s+([A-Z][a-z]+)\.?\s+(\d{4})/
          .freeze
        WRITTEN_DATE_MONTH_FIRST = /\A([A-Z][a-z]+)\.?\s+(\d{1,2}),\s*(\d{4})/
          .freeze
        BRACKETED_DATE = Regexp.union(
          /\A\d{4}\z/,
          /\A\d{1,2} [A-Z][a-z]+ \d{4}\z/,
          /\A[A-Z][a-z]+ \d{1,2}, \d{4}\z/,
        ).freeze

        # A bracket's content that is a date alone is the bracket's own
        # ("[2017-04-20]", "[viewed …]"): never the publication date
        def bracketed_date?(rest)
          close = rest.index("]") or return false
          head = rest[0...close]
          return false if head.empty? || head.match?(/[.\[]/)

          head.match?(BRACKETED_DATE)
        end

        def written_date(rest)
          m = WRITTEN_DATE_DAY_FIRST.match(rest)
          if m
            return nil if rest[m[0].length] == "]"
            return [m[0], { text: m[0], day: m[1], month: m[2], year: m[3] }]
          end
          m = WRITTEN_DATE_MONTH_FIRST.match(rest) or return nil
          return nil if rest[m[0].length] == "]"
          [m[0], { text: m[0], month: m[1], day: m[2], year: m[3] }]
        end

        # 7.9 numeration and pagination: volume, issue, then the pages,
        # each a labelled unit of the resource's own terms
        def extent(rest)
          labels = %w[pages page volume issue].filter_map { |key| unit_label(key) }
            .uniq
          return nil if labels.empty?

          alternation = labels.map { |label| Regexp.escape(label) }.join("|")
          unit = "(?:#{alternation})\\s*[^,\\s]+?(?=[,\\s]|\\z|\\.)"
          pattern = Regexp.new(
            "\\A#{unit}(?:\\s*,\\s*#{unit})*",
            Regexp::IGNORECASE,
          )
          m = pattern.match(rest) or return nil
          value = { text: m[0] }
          m[0].scan(Regexp.new("(#{alternation})\\s*([^,\\s]+)",
                               Regexp::IGNORECASE)).each do |label, part|
            key = if label.casecmp?(unit_label("volume")) then :volume
                  elsif label.casecmp?(unit_label("issue")) then :issue
                  else :pages
                  end
            value[key] = part
          end
          [m[0], value]
        end

        def unit_label(key)
          label = @i18n.label(key)
          return "" if label == key

          label.include?("%") ? label.split("%").first.strip : label
        end

        ID_SCHEMES = %w[ISBN ISSN ISMN ISAN ISRC ISWC ISTC].freeze
        ID = /\A(#{ID_SCHEMES.join('|')})\s*([\dXx][\dXx\s-]*)/i.freeze
        DOI_URI = %r{\A(https?://(?:dx\.)?doi\.org/\S+|doi:\s*\S+)}.freeze
        OTHER_ID = /\A([A-Z][A-Z0-9\/-]*)\s+([A-Z]?\d[\w.:-]*)/.freeze

        # 7.11 identifiers: the standard schemes, a DOI as its HTTP URI,
        # or a designation-like identifier ("ISO 712", "RFC 8446")
        def identifier(rest)
          m = ID.match(rest)
          if m
            content = m[2].strip.sub(/[.,;]\z/, "")
            return ["#{m[1]} #{content}",
                    { text: "#{m[1]} #{content}", type: m[1], value: content }]
          end
          m = DOI_URI.match(rest)
          if m
            value = m[1].sub(/[.,;]\z/, "")
            return [value, { text: value, type: "DOI", value: value }]
          end
          m = OTHER_ID.match(rest) or return nil
          ["#{m[1]} #{m[2]}", { text: "#{m[1]} #{m[2]}", type: m[1],
                               value: m[2] }]
        end

        # 7.12 availability and location: the availability label, then the
        # URI; an access location ("At: …") carries its own label
        def location(rest)
          label = @i18n.label("available_from")
          at = @i18n.label("at_url")
          match_label = [label, at].reject(&:empty?).uniq
          used = match_label.find do |l|
            rest.match?(/\A#{Regexp.escape(l)}\s*/)
          end
          body = used ? strip_label(rest, used) : rest
          m = /\A(\S+)/.match(body) or return nil
          uri = m[1].sub(/[.,;]\z/, "")
          return nil unless used == at || uri.match?(%r{\A(?:https?|ftp)://})

          raw = used ? "#{used} #{uri}" : uri
          [raw, { text: raw, uri: uri }]
        end

        # 7.7 date of citation: the bracketed viewed/accessed date, the
        # label as the language pack renders it ("[viewed: …]", or the
        # standard's "[viewed 2012-06-18]")
        def access(rest)
          labels = %w[viewed accessed consulted].filter_map do |key|
            label = @i18n.label(key)
            label unless label.empty?
          end.uniq
          return nil if labels.empty?

          pattern = /\A\[(#{labels.map { |label| Regexp.escape(label) }.join('|')})(?:[:\s]\s*)([^\[\]]+)\]/
          m = pattern.match(rest) or return nil
          [m[0], { text: m[0], label: m[1], date: m[2].strip }]
        end

        # 7.7 date of update/revision: the bracketed date ("[2021-06]")
        def updated(rest)
          m = /\A\[(\d{4}(?:-\d{2}(?:-\d{2})?)?)\]/.match(rest) or return nil
          [m[0], { text: m[0], date: m[1] }]
        end

        # 7.15 size: a measurement with its unit
        def size(rest)
          m = /\A([\d.,]+\s*(?:cm|mm|in|MB|GB|kB|TB|pages?|p\.|vol\.))/i
            .match(rest) or return nil
          [m[0], { text: m[0], value: m[0] }]
        end

        # 7.15 rights metadata: the copyright line, then the licence
        COPYRIGHT = /\A© (\d{4}(?:[–-]\d{4})?)(?: ([^.]+?))?\.(?=\s|\z)/.freeze
        LICENCE = /\A\s*License: (.+?)\.(?=\s|\z)/.freeze

        def rights(rest)
          parts = []
          value = {}
          if (m = COPYRIGHT.match(rest))
            parts << m[0]
            value[:year] = m[1]
            value[:owner] = m[2] if m[2]
            rest = rest[m[0].length..]
          end
          if (m = LICENCE.match(rest))
            parts << m[0]
            value[:license] = m[1]
          end
          return nil if parts.empty?

          text = parts.map { |part| part.strip.sub(/\.\z/, "") }.join(". ")
          value[:text] = text
          [text, value]
        end

        RELATION_LABEL = /\A([A-Z][^:.\]]{1,60}):\s(?=\S)/.freeze
        # A reference ends where the next relation begins, or where the
        # citing reference resumes: its copyright line, its location, its
        # viewed date
        RELATION_END = /\s(?=[A-Z][^:.\]]{0,60}:\s\S)|\s(?=©)|
                        \s(?=(?:Available from|Available at|At|License|Licence|In):\s)|
                        \s\[(?:viewed|accessed|consulted)/x.freeze

        # 7.14 relationships: "{label}: {reference}." per relation, the
        # reference running to the next label, the viewed date or the end
        def relation(rest)
          entries = []
          loop do
            m = RELATION_LABEL.match(rest) or break
            tail = rest[m[0].length..]
            stop = tail.index(RELATION_END) || tail.length
            reference = tail[0...stop].rstrip.sub(/\.\z/, "")
            entries << "#{m[1]}: #{reference}"
            rest = tail[stop..].to_s.lstrip
          end
          return nil if entries.empty?

          raw = entries.map { |e| "#{e}." }.join(" ").chomp(".")
          [raw, { text: raw, relations: entries }]
        end

        def title_open
          @style.templates.title_open.to_s
        end

        def title_close
          @style.templates.title_close.to_s
        end
      end
    end
  end
end
