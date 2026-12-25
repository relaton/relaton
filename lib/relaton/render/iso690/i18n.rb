# frozen_string_literal: true

require "lutaml/model"
require_relative "../../context"

module Relaton
  module Render
    module Iso690
      # Language-specific labels and typographic punctuation, declared per
      # language in i18n/<lang>.yml. Adding a language adds a YAML
      # declaration — no code. A style instance's localized strings overlay
      # the language pack; language-varying intra-element punctuation
      # (e.g. French " : " production separator) is declared under
      # `punct:`.
      class I18n < Lutaml::Model::Serializable
        attribute :lang, :string, default: "en"
        attribute :labels, :hash, default: {}
        attribute :punct, :hash, default: {}
        # The bracket-pair order (relaton#748): a list of open punct roles,
        # e.g. ["open-paren", "open-square", "open-tortoise"] for the JIS
        # nesting
        attribute :nesting, :string, collection: true, default: ["open-paren"]

        key_value do
          map "lang", to: :lang
          map "labels", to: :labels
          map "punct", to: :punct
          map "nesting", to: :nesting
        end

        def label(key)
          labels.fetch(key.to_s, key.to_s)
        end

        def punct_fetch(key, default)
          punct.fetch(key, default)
        end

        # The pack's punctuation profile, resolved on read: a caller's
        # overlay and the style's own locale both land in `punct` after
        # the pack loads, and the profile must see them
        # The pack's `nesting:` list (its bracket-pair order) rides with
        # the punctuation: the profile resolves a group's pair from both.
        def punctuation
          Punctuation.new(punct, nesting)
        end

        # Style-instance localized strings win over the language pack.
        def overlay!(locale)
          labels.merge!(locale.label_map)
          punct.merge!(locale.punct || {})
          self
        end

        # Runtime label overrides (a caller's i18n hash): the pack's label
        # names win as the key mapping; unknown keys are ignored. The
        # caller's `punct` subtree carries through (the 1.x behaviour,
        # relaton#597): a flavor declares its bibliography punctuation --
        # e.g. metanorma-iso's `punct: biblio-terminator: ""` suppressing
        # the entry-final period -- in the same isodoc i18n hash that
        # passes the labels.
        def overlay_hash!(hash)
          known = %w[
            edition series_no report_no available_from in and oxford_comma
            ed eds date_range others no_date no_author at
            edition_ordinal edition_cardinal version_cardinal
          ]
          hash.each do |key, value|
            labels[key.to_s] = value if known.include?(key.to_s) && !value.nil?
          end
          # callers symbolize the hash to varying depths (Relaton::Render
          # General#deep_symbolize, metanorma-utils); the punct keys land
          # stringified either way
          sub = hash["punct"] || hash[:punct]
          punct.merge!(sub.to_h { |k, v| [k.to_s, v] }) if sub.is_a?(Hash)
          self
        end

        # ISO 639-2 (B/T) → the ISO 639-1 code the packs are named by.
        # Relaton data and Metanorma documents carry "eng", "fra", "deu", …;
        # the packs are en/fr/de/… (metanorma/metanorma-pdfa#193: data
        # language "eng" was warned about once per process).
        LANG_ALIASES = {
          "eng" => "en", "fra" => "fr", "fre" => "fr",
          "deu" => "de", "ger" => "de",
          "jpn" => "ja", "zho" => "zh", "chi" => "zh",
          "est" => "et"
        }.freeze

        class << self
          def load(lang = "en")
            code = normalize_lang(lang)
            path = File.join(__dir__, "i18n", "#{code}.yml")
            unless File.file?(path)
              # 1.x carried declarations for every locale isodoc uses; the
              # v2 packs are per-style data. Unknown languages fall back to
              # the English pack rather than killing the whole conversion.
              fallback_warn(code)
              path = File.join(__dir__, "i18n", "en.yml")
              raise ArgumentError, "no i18n declarations for language #{code}" unless File.file?(path)
              # The pack supplies the labels; the requested language still
              # governs localization (bilingual titles select by it)
              return from_yaml(File.read(path)).tap { |i| i.lang = code }
            end

            from_yaml(File.read(path))
          end

          def normalize_lang(lang)
            raw = lang.to_s.strip
            return "en" if raw.empty?

            LANG_ALIASES.fetch(raw.downcase, raw)
          end

          # Warn once per language, per Ractor: the memo is a Context slot
          # (docs/ractor.md) — a class ivar raises Ractor::IsolationError in
          # a worker, and one Ractor's warning says nothing about another's.
          def fallback_warn(code)
            warned = Relaton::Context.current.fetch(:render_i18n_fallback_warned) { {} }
            warned[code] and return
            warned[code] = true
            warn "relaton-render: no i18n declarations for language " \
                 "#{code}; falling back to en"
          end

          # Drop this Ractor's warn-once memo (the spec seam).
          def reset!
            Relaton::Context.current.reset(:render_i18n_fallback_warned)
          end
        end
      end
    end
  end
end
