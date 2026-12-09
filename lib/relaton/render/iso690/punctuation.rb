# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      # The punctuation profile of a language pack: the characters a
      # citation's separators and pairs take, and the space a separator
      # carries after it. Every character is pack data (`punct:` in
      # `i18n/<lang>.yml`); the Latin set a pack departs from is the ISO
      # 690 default and never an engine decision. The Japanese pack
      # declares JIS Z 8301:2019's, whose fullwidth separators take no
      # space after them, so its serial separator is "，" and not ", ".
      class Punctuation
        attr_reader :period, :comma, :colon, :semicolon, :open_paren,
                    :close_paren, :separator_space

        # `nesting` is the pack's bracket-pair order (relaton#748): the
        # pairs a group renders at successive depths, each named by its
        # open punct role. A pack without it nests the ASCII pair only.
        def initialize(punct = {}, nesting = ["open-paren"])
          @punct = punct || {}
          @nesting = nesting
          @period = fetch("period", ".")
          @comma = fetch("comma", ",")
          @colon = fetch("colon", ":")
          @semicolon = fetch("semicolon", ";")
          @open_paren = fetch("open-paren", "(")
          @close_paren = fetch("close-paren", ")")
          @separator_space = fetch("separator-space", " ")
        end

        # A list's separator, and a locality group's (ISO 690 clause 7.9:
        # "vol. 8, no. 1, pp. 32–36"): the profile's comma with the space
        # that follows a separator
        def serial_separator
          "#{comma}#{separator_space}"
        end

        # The bracket pairs in nesting order, resolved from the pack's
        # `nesting` list of open punct keys (each pair's close is the same
        # role's close- form; undeclared roles take the ASCII pair). A pack
        # without the list nests its first pair only - the Latin
        # single-pair tradition. relaton#748.
        def nesting_pairs
          @nesting.map do |key|
            role = key.to_s.delete_prefix("open-")
            [fetch(key.to_s, "("), fetch("close-#{role}", ")")]
          end
        end

        # The pair a group renders at a nesting depth; past the declared
        # order the innermost declared pair repeats.
        def pair_at(depth)
          pairs = nesting_pairs
          pairs.fetch(depth, pairs.last)
        end

        # The end of a sentence: the profile's period with the same space
        def sentence_separator
          "#{period}#{separator_space}"
        end

        # The separators the template cleanup collapses, whichever the
        # profile writes (a pack may decline a role, as JIS declines the
        # semicolon)
        def separators
          [period, comma, colon, semicolon].reject(&:empty?)
        end

        # The separator characters as one alternation, escaped
        def separator_class
          Regexp.union(separators)
        end

        # The closing parens a terminator may open with: the profile's
        # pair, and the ASCII pair a Latin-script template declares over a
        # non-Latin language pack
        def closing
          [close_paren, ")"].uniq
        end

        def opening
          [open_paren, "("].uniq
        end

        private

        # An empty declaration stands (the JIS profile's separator takes
        # no space): only an undeclared role takes the default
        def fetch(key, default)
          value = @punct[key]
          value.nil? ? default : value.to_s
        end
      end
    end
  end
end
