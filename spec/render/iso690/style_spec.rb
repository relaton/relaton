# frozen_string_literal: true

require_relative "../spec_helper"
require "tmpdir"
require "relaton/bib"

RSpec.describe Relaton::Render::Iso690::Style do
  describe ".load" do
    it "loads a named instance from the styles directory" do
      expect(described_class.load("author-date").name)
        .to eq "ISO 690 (name and date)"
    end

    it "loads an instance by path" do
      path = File.join(__dir__, "../fixtures/style-variant.yml")
      expect(described_class.load(path).name).to eq "variant"
    end

    it "raises for an unknown style" do
      expect { described_class.load("turbabian") }
        .to raise_error ArgumentError, /unknown style turbabian/
    end

    it "loads a shipped pack, which declares the language it speaks" do
      style = described_class.load("author-date")

      expect(style.language_version).to eq described_class::LANGUAGE_VERSION
    end

    it "rejects an instance written for a language version it does not speak" do
      path = File.join(Dir.mktmpdir, "future.yml")
      File.write(path, <<~YML)
        name: from-the-future
        language_version: "9.0"
        templates:
          citation: "{{title}}"
      YML

      expect { described_class.load(path) }
        .to raise_error ArgumentError,
                        /written for citation-style language 9.0; this engine speaks/
    end

    it "loads an instance that names no language version" do
      path = File.join(__dir__, "../fixtures/style-variant.yml")
      expect(described_class.load(path).language_version).to be_nil
    end

    it "gives a pack the inherited kinds composed in its own reference form (relaton#742)" do
      style = described_class.load("ieee-sa")

      expect(style.template_for("program")).to start_with "{{creator}}, {{title}}."
      expect(style.template_for("program")).to include "{{location}}", "{{access}}"
      expect(style.template_for("dataset")).to start_with "{{creator}}, {{title}}."
      expect(style.template_for("unpublished")).to start_with "{{creator}}, {{title}}{{medium}}."
    end

    it "keeps a reference's house group in an inherited kind by its elements" do
      style = described_class.load("lncs")

      expect(style.template_for("program"))
        .to start_with("{{creator}}: {{title}}.")
        .and include("{{production}} {{dategroup}}.", "{{location}}", "{{access}}")
    end

    it "keeps a reference's parenthesized date in an inherited kind" do
      style = described_class.load("apa")

      expect(style.template_for("program"))
        .to start_with("{{creator}} ({{date}}). {{title}}.")
        .and include("{{production}}.", "{{location}}", "{{access}}")
    end

    it "keeps a creator-attached dategroup and wrapped production for BIPM-shaped packs" do
      path = File.join(Dir.mktmpdir, "bipm-like.yml")
      File.write(path, <<~YML)
        name: bipm-like
        templates:
          reference: "{{creator}} {{dategroup}} {{title}}. {{medium}}. {{edition}}. {{series}}. ({{production}}) {{date}}. {{size}}. {{identifier}}. {{location}}."
      YML
      style = described_class.load(path)

      expect(style.template_for("program"))
        .to start_with("{{creator}} {{dategroup}} {{title}}.")
        .and include("({{production}}).", "{{location}}", "{{access}}")
      expect(style.template_for("program")).not_to include("{{date}}")
      expect(style.template_for("dataset"))
        .to start_with("{{creator}} {{dategroup}} {{title}}. {{edition}}. {{medium}}.")
        .and include("{{location}}. {{size}}.")
    end

    it "preserves clause-8 access date and order when reference omits {{access}} (relaton#813)" do
      path = File.join(Dir.mktmpdir, "bsi-like.yml")
      File.write(path, <<~YML)
        name: bsi-like
        templates:
          reference: "{{creator}}. {{title}}. {{medium}}. {{edition}}. {{series}}. ({{production}}) {{date}}. {{size}}. {{extent}}. {{identifier}}. {{location}}"
      YML
      style = described_class.load(path)

      expect(style.template_for("program"))
        .to include("({{production}}) {{date}}.", "{{location}}.", "{{access}}.")
      expect(style.template_for("dataset"))
        .to include("{{edition}}. {{medium}}.", "{{location}}. {{size}}.")
      expect(style.template_for("unpublished"))
        .to include("{{title}}{{medium}}.", "{{location}}.", "{{access}}.")

      model = Relaton::Bib::Item.from_xml(<<~XML)
        <bibitem type="software">
          <title>metanorma-standoc</title>
          <date type="published"><on>2019-09-04</on></date>
          <date type="accessed"><on>2023-09-07</on></date>
          <uri>https://example.org/repo</uri>
        </bibitem>
      XML
      rendered = Relaton::Render::Iso690::Renderer.new(style: path).render(model)
      expect(rendered).to end_with "[viewed: September 7, 2023]."
    end

    it "carries the base entry's non-template knobs into the composed kind" do
      style = described_class.load("ieee-sa")
      program = style.type_template_for("program")

      expect(program.creator_fallback).to eq "publisher_name"
      expect(program.inherit).to be(true)
    end

    it "leaves the base entry verbatim where the reference names no slot at all" do
      path = File.join(Dir.mktmpdir, "literal.yml")
      File.write(path, "name: literal\ntemplates:\n  reference: \"Literal only.\"\n")
      style = described_class.load(path)

      expect(style.template_for("program")).to include "{{location}}"
    end

    it "leaves a pack's other kinds to its own reference template" do
      path = File.join(Dir.mktmpdir, "bare.yml")
      File.write(path, "name: bare\ntemplates:\n  reference: \"{{title}}.\"\n")
      style = described_class.load(path)

      expect(style.template_for("standard")).to eq "{{title}}."
      expect(style.template_for("monograph")).to eq "{{title}}."
      expect(style.template_for("program")).to include "{{title}}.", "{{location}}", "{{access}}"
    end

    it "keeps the kinds the pack declares as it wrote them, home split included" do
      style = described_class.load("ieee-sa")

      expect(style.template_for("continuing")).to include "{{series}}"
      expect(style.type_template_for("continuing").series).to include "{{seriestitle}}"
      expect(style.per_type.select { |t| t.type == "report" }.size).to eq 2
      expect(style.template_for("report", home: true)).to eq "{{title}}"
    end

    it "composes every marked kind of every shipped pack cleanly from its reference" do
      base = described_class.load("author-date")
      marked = base.per_type.select(&:inherit).map(&:type)
      house_groups = described_class::HOUSE_GROUPS

      %w[apa chicago ieee-sa lncs mla jis-en jis-ja].each do |pack|
        style = described_class.load(pack)
        marked.each do |kind|
          composed = style.type_template_for(kind)
          expect(composed).not_to be_nil, "#{pack} #{kind}: no inherited entry"

          tmpl = composed.template
          expect(tmpl.count("(")).to eq(tmpl.count(")")), "#{pack} #{kind}: unbalanced () in #{tmpl}"
          expect(tmpl.count("（")).to eq(tmpl.count("）")), "#{pack} #{kind}: unbalanced （） in #{tmpl}"
          expect(tmpl).not_to match(/\(\s*\)|（\s*）|\.\s*,|。。|\.\s*\./),
                              "#{pack} #{kind}: malformed punctuation in #{tmpl}"
          expect(tmpl).not_to match(/\}\}\{\{(?!medium\}\})/),
                              "#{pack} #{kind}: concatenated slots in #{tmpl}"

          base_entry = base.type_template_for(kind)
          allowed = base_entry.template.scan(/\{\{\s*([\w-]+)\s*\}\}/)
            .flatten.map { |s| s.delete("_").downcase }
          named = tmpl.scan(/\{\{\s*([\w-]+)\s*\}\}/)
            .flatten.map { |s| s.delete("_").downcase }
          foreign = named.reject do |slot|
            allowed.include?(slot) ||
              (house_groups.key?(slot) && (house_groups[slot] & allowed).any?)
          end
          expect(foreign).to(be_empty, "#{pack} #{kind}: names #{foreign.inspect} outside the kind")
        end
      end

      jis_ja = described_class.load("jis-ja")
      expect(jis_ja.template_for("cartographic")).to include("（{{series}}）。{{edition}}。")
      expect(jis_ja.template_for("cartographic")).not_to include(".")
      jis_en = described_class.load("jis-en")
      expect(jis_en.template_for("cartographic")).to include("({{series}}). {{edition}}.")
    end

    it "leaves the base style's own kinds as they are" do
      expect(described_class.load("author-date").per_type.size).to eq 18
    end
  end

  describe "#template_for" do
    subject(:style) { described_class.load("author-date") }

    it "selects the per-type template by clause 8 kind lookup" do
      expect(style.template_for("serial_part")).to include "{{componentPart}}"
      expect(style.template_for("standard")).to include "{{status}}"
    end

    it "falls back to the general reference template" do
      expect(style.template_for("moving-image"))
        .to eq style.templates.reference
    end
  end

  describe "#render_name" do
    subject(:style) { described_class.load("author-date") }

    it "upcases the surname through the name template" do
      expect(style.render_name(surname: "Farrar", given: "Frederic William"))
        .to eq "FARRAR, Frederic William"
    end

    it "drops the separator with an absent given name" do
      expect(style.render_name(surname: "Homer", given: "")).to eq "HOMER"
    end
  end

  describe "scheme locale" do
    it "overlays the language pack" do
      style = described_class.load(
        File.join(__dir__, "../fixtures/style-variant.yml"),
      )
      i18n = Relaton::Render::Iso690::I18n.load("fr").overlay!(
        style.scheme.locale,
      )
      expect(i18n.label("and")).to eq "ainsi que"
    end
  end
end

RSpec.describe Relaton::Render::Iso690::Style do
  context "canonical jis packs" do
    it "loads by registry name and carries the jis scheme" do
      style = described_class.load("jis-en")
      expect(style.family).to eq "iso690"
      # the JIS-approved instance: short cites do not derive from the
      # reference (metanorma-jis carries the approved presentation)
      expect(style.scheme.short_from_reference).to be(false)
      expect(style.rules).to include("component_part" => "jis_component_part")
      expect(style.per_type.map(&:type)).to include("report", "monograph")
    end
  end

  context "delta packs" do
    def write_pack(name, yaml)
      path = File.join(Dir.mktmpdir, "#{name}.yml")
      File.write(path, yaml)
      path
    end

    it "merges perType per type key, keeps the base's other patterns" do
      base = write_pack("delta-base", <<~YML)
        name: delta base
        perType:
          - type: monograph
            template: "BASE {{title}}"
          - type: article
            template: "BASE-A {{title}}"
      YML
      delta = write_pack("delta-pack", <<~YML)
        name: delta pack
        extends: #{base}
        perType:
          - type: article
            template: "DELTA-A {{title}}"
      YML
      style = described_class.load(delta)
      expect(style.template_for("article")).to eq "DELTA-A {{title}}"
      expect(style.template_for("monograph")).to eq "BASE {{title}}"
    end

    it "merges labels per key and name-form knobs only when undeclared" do
      base = write_pack("label-base", <<~YML)
        name: label base
        scheme:
          nameForm:
            invertedAll: true
            initials: true
          locale:
            labels:
              "and": "&"
      YML
      delta = write_pack("label-pack", <<~YML)
        name: label pack
        extends: #{base}
        scheme:
          nameForm:
            surnameUpcase: false
          locale:
            labels:
              series_no: ""
      YML
      style = described_class.load(delta)
      # a knob at the model default counts as unset: it inherits
      expect(style.scheme.name_form.surname_upcase).to be(false) # declared wins
      expect(style.scheme.name_form.initials).to be(true) # inherited
      expect(style.scheme.name_form.inverted_all).to be(true) # inherited
      expect(style.scheme.locale.label_map["and"]).to eq "&" # inherited
      expect(style.scheme.locale.label_map["series_no"]).to eq "" # declared
    end

    it "lets a delta label win per key and a named attribute assert over the base's labels" do
      base = write_pack("label-base2", <<~YML)
        name: label base 2
        scheme:
          locale:
            availableAt: "Available at:"
            labels:
              "and": "&"
      YML
      delta = write_pack("label-delta2", <<~YML)
        name: label delta 2
        extends: #{base}
        scheme:
          locale:
            availableAt: "\u5165\u624B\u5148\uFF1A"
            labels:
              "and": ""
      YML
      style = described_class.load(delta)
      expect(style.scheme.locale.label_map["and"]).to eq "" # declared wins
      expect(style.scheme.locale.label_map["available_from"])
        .to eq "\u5165\u624B\u5148\uFF1A" # named attribute asserts
    end

    it "unions requires and resolves the pack taxonomy before Kinds" do
      base = write_pack("req-base", <<~YML)
        name: req base
        requires: [production_order]
      YML
      delta = write_pack("req-pack", <<~YML)
        name: req pack
        extends: #{base}
        requires: [extent_units]
        types:
          article-journal: continuing
          dataset: webdoc
      YML
      style = described_class.load(delta)
      expect(style.requires.sort).to eq %w[extent_units production_order]
      expect(style.kind_for("article-journal")).to eq "continuing"
      expect(style.kind_for("dataset")).to eq "webdoc"
      expect(style.kind_for("book")).to eq "monograph" # Kinds fallthrough
    end
  end
end
