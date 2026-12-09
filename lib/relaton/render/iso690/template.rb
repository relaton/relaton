# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      # A citation template as declared in a style instance: literal text
      # interleaved with {{slot}} placeholders resolved against the ISO 690
      # data element inventory. A leading literal attaches to the first
      # slot, and a literal between two slots to the preceding one, so an
      # absent field never orphans punctuation around it. The last rendered
      # slot gives up its trailing literal in favour of the template
      # terminator, appended once when any field rendered and the output
      # does not already end with it.
      class Template
        SLOT = /\{\{\s*([\w-]+)\s*\}\}/.freeze

        # The template's literal group delimiters: parenthetical and
        # bracketed pairs, ASCII and fullwidth (CJK). They balance on the
        # template alone — data text (a series run "(N.S.)", a date
        # "[2018-11]") carries delimiters of its own that are no part of
        # the template's group structure
        GROUP_CLOSE_RUN = /\A[）)\]］〕]+/.freeze
        GROUP_CLOSE_HEAD = /\A[）)\]］〕]/.freeze
        GROUP_PART = /\A[）)\]］〕]|[（(\[［〔]\z/.freeze
        GROUP_OPEN = /[（(\[［〔]\z/.freeze
        GROUP_OPEN_SPLIT = /\A(.*)([（(\[［〔])\z/.freeze
        # Each closing delimiter and the opening it pairs with
        GROUP_PAIRS = {
          ")" => "(", "）" => "（",
          "]" => "[", "］" => "［",
          "〕" => "〔",
        }.freeze

        Field = Struct.new(:present?, :text)

        def initialize(source, i18n: nil)
          @chunks = []
          @terminator = ""
          @punctuation = i18n.nil? ? Punctuation.new : i18n.punctuation
          scan(source.to_s)
        end

        # The short cite renders the reference with the first-biblio
        # marker appended to its first component: isodoc's styled
        # references (eref2linkshort) split there (the 1.x
        # fmt-first-biblio-delim)
        def evaluate_short(fields, delim)
          present = present_indices(fields)
          return "" if present.empty?

          # The split marker follows the leading run of present slots
          # (the 1.x first SEGMENT: "{{creator}}{{role}}" splits after
          # the role), before the first literal that follows it
          lead_slots = []
          @chunks.each_with_index do |(kind, _value), i|
            break if kind != :slot || !present.include?(i)

            lead_slots << i
          end
          split_at = lead_slots.last ? lead_slots.last + 1 : nil

          out = +""
          @chunks.each_with_index do |(kind, value), i|
            text =
              case kind
              when :slot
                field = fields[normalise(value)]
                next unless field&.present?

                field.text
              else
                next unless bridged?(i, present)

                value
              end
            if split_at == i
              out << fieldless(lead_slots, fields) if false
              out << delim.to_s
              split_at = nil
            end
            out << text unless text.nil?
          end
          out << delim.to_s if split_at == @chunks.length
          terminate(out).rstrip
        end

        # 1.x segment-join semantics: present elements joined with the
        # template's separators — a literal renders only when it
        # separates (a run of absent elements between) two present
        # elements; leading and trailing literals drop with the
        # elements they would have attached to
        def evaluate(fields)
          present = present_indices(fields)
          return "" if present.empty?

          out = +"".dup
          # Parenthetical and bracketed groups balance on the template's
          # literal delimiters alone (GROUP_PAIRS): data text carries
          # delimiters of its own that are no part of the template's
          # group structure. The pair a group renders is the pack's
          # nesting order at the group's depth (relaton#748): JIS nests
          # （） → ［］ → 〔〕, the Latin packs nest their single pair.
          group_stack = []
          @chunks.each_with_index do |(kind, value), i|
            if kind == :slot
              field = fields[normalise(value)]
              out << field.text if field&.present?
            elsif value.to_s.match?(GROUP_CLOSE_HEAD)
              # Symmetric close: with no pending open the close delimiter
              # drops, and any trailing punctuation bridges normally
              closes = value.to_s[GROUP_CLOSE_RUN]
              emitted = [group_stack.size, closes.size].min
              if emitted.positive?
                # The closes close the innermost groups first, each in the
                # pair its depth opened with
                out << group_stack.pop(emitted).reverse.join +
                  value.to_s[closes.size..].to_s
              else
                rest = value.to_s.sub(GROUP_CLOSE_RUN, "")
                # the trailing separator of a dropped group bridges as
                # though the group were never there
                if !rest.empty? && present.any? { |j| j > i } &&
                   group_gap?(i, present)
                  out << rest
                end
              end
            elsif value.to_s.match?(GROUP_OPEN)
              # A literal opening a parenthetical or bracketed group
              # ("({{series}})", "[{{updated}}]", "。（{{series}}）")
              # attaches its opening delimiter to the slot it opens —
              # the pair drops with an absent element, while any leading
              # punctuation bridges normally
              lead, paren = value.to_s.match(GROUP_OPEN_SPLIT).captures
              out << lead if bridged_text?(i, lead, present)
              if present.include?(i + 1)
                warn "DBG open literal #{paren.inspect} stack #{group_stack.inspect} present #{present.inspect} i #{i}"
                # The outermost group renders the pair its template wrote;
                # a group inside another group renders the pack's nesting
                # order at its depth (relaton#748) - JIS nests
                # （） → ［］ → 〔〕, the Latin packs repeat their single pair
                if group_stack.empty?
                  out << paren
                  # GROUP_PAIRS is keyed by the close: the value IS the
                  # open, so the close of the written open is the key
                  group_stack << GROUP_PAIRS.key(paren)
                else
                  open, close = @punctuation.pair_at(group_stack.size)
                  out << open
                  group_stack << close
                end
                warn "DBG after open: out #{out.inspect} stack #{group_stack.inspect}"
              end
            elsif bridged?(i, present) ||
                  (value.include?("<") && present.any? { |j| j < i })
              # markup attaches to the element it closes
              out << value
            elsif close_pending_paren?(out, value)
              out << value
            end
          end
          # The terminator's leading closes close the open groups innermost
          # first, each in the pair its depth opened with (relaton#748);
          # anything after the run rides with append_terminator. A close
          # run longer than the open groups keeps only the stack's closes —
          # the excess had no open to balance.
          run = @terminator[GROUP_CLOSE_RUN].to_s
          if group_stack.any? && run.size.positive?
            emitted = [run.size, group_stack.size].min
            popped = group_stack.pop(emitted)
            warn "DBG termpop: stack-before " + group_stack.inspect + " popped " + popped.inspect
            out << popped.reverse.join
            @terminator = @terminator[run.size..].to_s
          end
          terminate(out).rstrip
        end

        private

        def scan(source)
          rest = source
          while (slot = SLOT.match(rest))
            @chunks << [:text, rest[0...slot.begin(0)]] if
              slot.begin(0).positive?
            @chunks << [:slot, slot[1]]
            rest = rest[slot.end(0)..]
          end
          @terminator = rest
        end

        def present_indices(fields)
          @chunks.each_index.select do |i|
            kind, value = @chunks[i]
            next false unless kind == :slot

            field = fields[normalise(value)]
            !field.nil? && field.present?
          end
        end

        # The texts between this close and the last present slot are
        # all parenthetical- or bracketed-group parts (each dropped or
        # partial); with no present element to bridge from, nothing
        # separates
        def group_gap?(index, present)
          left = present.select { |i| i < index }.max
          return false unless left

          @chunks[(left + 1)...index].all? do |(_, text)|
            text.to_s.match?(GROUP_PART)
          end
        end

        # The leading punctuation of a paren-opening literal bridges
        # per the segment-join rule (a bare paren has no lead)
        def bridged_text?(index, lead, present)
          return true if lead.empty?

          first_slot = @chunks.index { |(kind, _)| kind == :slot }
          return present.include?(first_slot) if index < first_slot

          left = present.select { |i| i < index }.max
          left && present.any? { |i| i > index } &&
            !@chunks[(left + 1)...index].any? do |(kind, _)|
              kind == :text
            end
        end

        # A literal is the trailing separator of the element that
        # precedes it: it renders when that element renders and a
        # later element renders, and it is the FIRST literal of its
        # gap (the 1.x segment join — absent elements between two
        # present ones leave the single separator that follows the
        # earlier present element; an absent slot directly before a
        # present one, as "{{date}}{{disambiguator}}, {{access}}",
        # does not swallow it). A leading literal (no slot precedes
        # it) attaches to the first slot, emitting only when that
        # slot is present.
        def bridged?(index, present)
          first_slot = @chunks.index { |(kind, _)| kind == :slot }
          return present.include?(first_slot) if index < first_slot

          left = present.select { |i| i < index }.max
          left && present.any? { |i| i > index } &&
            !@chunks[(left + 1)...index].any? do |(kind, _)|
              kind == :text
            end
        end

        # A template's paired literal ("({{production}})") closes even
        # when nothing follows the present element it wraps. Fullwidth
        # parens (CJK) pair the same way
        def close_pending_paren?(out, value)
          return false unless value.start_with?(*GROUP_PAIRS.keys)

          opens = out.count(GROUP_PAIRS.values.uniq.join)
          closes = out.count(GROUP_PAIRS.keys.join)
          opens > closes
        end

        # 1.x punctuation cleanup, in the profile's own characters, then the
        # terminator: a fullwidth stack collapses without a space, the CJK
        # packs declaring none after their separators
        def terminate(body)
          warn "DBG terminate in:  #{body.inspect}"
          body = colon_before_period(body)
          body = period_before_comma(body)
          body = comma_before_period(body)
          body = stacked_separators(body)
          body = doubled_period(body)
          body = colon_before_period(body)
          body = empty_pair_dropped(body)
          body = stray_spaces(body)
          warn "DBG terminate out: #{body.inspect}"
          append_terminator(body)
        end

        # A colon before a sentence period keeps its own spacing (": ."
        # into ": "): the no-place production's separator stays open
        def colon_before_period(body)
          colon = Regexp.escape(@punctuation.colon)
          period = Regexp.escape(@punctuation.period)
          body.gsub(/#{colon}\s*#{period}\s*/) do
            "#{@punctuation.colon}#{@punctuation.separator_space}"
          end
        end

        # A sentence period before a comma yields to the comma — the
        # serial date owns the separator (", 2013" over ". , 2013"). The
        # spaced form is the Latin one; the CJK packs set no space, and
        # there a period following a word character is a name's initial
        # and stands ("P.,", "GPS.，")
        def period_before_comma(body)
          period = Regexp.escape(@punctuation.period)
          comma = Regexp.escape(@punctuation.comma)
          body = body.gsub(/#{period}\s+#{comma}/) { @punctuation.comma }
          body.gsub(/(?<!\w)#{period}\s*#{comma}/) { @punctuation.comma }
        end

        # The reverse stack, unspaced: a comma's element went absent and
        # the sentence period stands
        def comma_before_period(body)
          period = Regexp.escape(@punctuation.period)
          comma = Regexp.escape(@punctuation.comma)
          body.gsub(/(?<!\w)#{comma}\s*#{period}/) do
            @punctuation.sentence_separator
          end
        end

        # Stacked separators around absent elements collapse into the
        # sentence separator (". : ." into ". ")
        def stacked_separators(body)
          separators = @punctuation.separator_class
          body.gsub(/(?:#{separators}\s+)+#{separators}/) do
            @punctuation.sentence_separator
          end
        end

        def doubled_period(body)
          period = Regexp.escape(@punctuation.period)
          body.gsub(/#{period}\s*#{period}/) do
            @punctuation.sentence_separator
          end
        end

        # An empty pair left by an absent element drops: every grouped
        # pair (GROUP_PAIRS, ASCII and fullwidth, parenthetical and
        # bracketed) and the profile's own pair
        def empty_pair_dropped(body)
          pairs = GROUP_PAIRS.map { |close, open| [open, close] }
          pairs << [@punctuation.open_paren, @punctuation.close_paren]
          pairs.uniq.each_with_object(body) do |(open, close), out|
            out.gsub!(/#{Regexp.escape(open)}\s*#{Regexp.escape(close)}/, "")
          end
        end

        def stray_spaces(body)
          body.gsub(/ +/, " ")
            .gsub(" #{@punctuation.comma}", @punctuation.comma)
        end

        def append_terminator(body)
          terminator = unbalanced_close(body, @terminator)
          return body if terminator.strip.empty?
          if terminator !~ /[<\w]/ && body.rstrip.end_with?(terminator.strip)
            return body
          end

          "#{body}#{terminator}"
        end

        # The terminator's closing delimiters stand only when the body
        # opened them (their opening died with an absent element);
        # parenthetical and bracketed pairs, ASCII and fullwidth, each
        # counted against its own opening (GROUP_PAIRS)
        def unbalanced_close(body, terminator)
          close = terminator[0]
          open = GROUP_PAIRS[close]
          return terminator unless open

          opened = body.count(open) - body.count(close)
          return terminator.sub(/\A#{Regexp.escape(close)}+/) { |closes| closes[0, opened] } if
            opened.positive?

          terminator.sub(/\A#{Regexp.escape(close)}+/, "")
        end

        def normalise(slot)
          slot.to_s.delete("_").downcase
        end
      end
    end
  end
end
