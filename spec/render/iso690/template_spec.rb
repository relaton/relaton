# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Relaton::Render::Iso690::Template do
  subject(:output) { described_class.new(source).evaluate(fields) }

  let(:field_class) { Relaton::Render::Iso690::Template::Field }
  let(:present_date) { true }
  let(:fields) do
    {
      "creator" => field_class[true, "FARRAR, Frederic William"],
      "title" => field_class[true, "_Eric, or Little by Little_"],
      "date" => field_class[present_date, "1971"],
      "series" => field_class[false, ""],
    }
  end

  context "with all fields present" do
    let(:source) { "{{creator}}. {{title}}. {{date}}." }

    it "joins fields through the literals between them" do
      expect(output).to eq "FARRAR, Frederic William. " \
                           "_Eric, or Little by Little_. 1971."
    end
  end

  context "with a middle field absent" do
    let(:source) { "{{creator}}. {{series}}. {{title}}." }

    it "joins the surviving fields" do
      expect(output).to eq "FARRAR, Frederic William. " \
                           "_Eric, or Little by Little_."
    end
  end

  context "with a relative path in a link" do
    let(:source) { "{{title}}. <fmt-link target='{{uri}}'>{{uri}}</fmt-link>" }
    let(:fields) do
      { "title" => field_class[true, "Schema"],
        "uri" => field_class[true, "../../plain/schema.exp"] }
    end

    it "keeps the parent-directory segments of the path" do
      expect(output).to include "<fmt-link target='../../plain/schema.exp'>" \
                                "../../plain/schema.exp</fmt-link>"
    end
  end

  context "with the final field absent" do
    let(:source) { "{{creator}}. {{title}}. {{date}}." }
    let(:present_date) { false }

    it "still terminates the output" do
      expect(output).to eq "FARRAR, Frederic William. " \
                           "_Eric, or Little by Little_."
    end
  end

  context "with a trailing separator after the last rendered field" do
    let(:source) { "{{surname}}, {{givenNames}}" }
    let(:fields) do
      { "surname" => field_class[true, "HOMER"],
        "givennames" => field_class[false, ""] }
    end

    it "gives up the separator" do
      expect(output).to eq "HOMER"
    end
  end

  context "with output already ending in the terminator" do
    let(:source) { "{{title}}." }

    it "does not double the terminator" do
      expect(output).to eq "_Eric, or Little by Little_."
    end
  end

  context "with a prefix literal" do
    let(:source) { "In: {{title}}." }

    it "attaches it to the field it prefixes" do
      expect(output).to eq "In: _Eric, or Little by Little_."
    end
  end

  context "with no field present" do
    let(:source) { "{{creator}}. {{date}}." }
    let(:fields) do
      { "creator" => field_class[false, ""],
        "date" => field_class[false, ""] }
    end

    it { is_expected.to be_empty }
  end

  context "with a sentence period colliding with a comma or period" do
    let(:fields) do
      { "title" => field_class[true, "_Cereals_"],
        "serialdate" => field_class[true, ", 2013–2014"],
        "identifier" => field_class[true, "ISO 20483"] }
    end
    let(:source) { "{{title}}. {{serialdate}}. {{identifier}}." }

    it "collapses the periods into the comma (the serial date owns the
        separator)" do
      expect(output).to eq "_Cereals_, 2013–2014. ISO 20483."
    end
  end

  context "with a fallback ending in its own period" do
    let(:fields) do
      { "title" => field_class[true, "_A journal_"],
        "date" => field_class[true, "n.d."],
        "identifier" => field_class[true, "ISSN: ISSN"] }
    end
    let(:source) { "{{title}}. {{date}}. {{identifier}}." }

    it "does not double the period" do
      expect(output).to eq "_A journal_. n.d. ISSN: ISSN."
    end
  end

  context "with absent elements between present ones (1.x segment join)" do
    let(:fields) do
      { "title" => field_class[true, "_A book_"],
        "medium" => field_class[false, ""],
        "edition" => field_class[false, ""],
        "production" => field_class[true, "London: Hamilton"],
        "date" => field_class[true, "1971"] }
    end
    let(:source) do
      "{{title}}. {{medium}}. {{edition}}. {{production}}. {{date}}."
    end

    it "joins the present elements with one separator" do
      expect(output).to eq "_A book_. London: Hamilton. 1971."
    end
  end

  context "with a paired literal around a trailing present element" do
    let(:fields) do
      { "title" => field_class[true, "_A book_"],
        "production" => field_class[true, "London: Hamilton"],
        "series" => field_class[false, ""] }
    end
    let(:source) { "{{title}}. ({{production}}) {{series}}." }

    it "closes the pair when nothing follows it (the enclosing pass
        tidies the spacing before the terminator)" do
      expect(output).to eq "_A book_. (London: Hamilton) ."
    end
  end

  context "with markup closing an absent element's group" do
    let(:fields) do
      { "seriestitle" => field_class[true, "Metrologia"],
        "seriesrun" => field_class[false, ""] }
    end
    let(:source) { "{{seriesTitle}} ({{seriesRun}})" }

    it "keeps the structural close for the enclosing template" do
      expect(output.rstrip).to eq "Metrologia"
    end
  end

  context "with a group close before the first present element" do
    let(:fields) do
      { "production" => field_class[false, ""],
        "date" => field_class[true, "1971"] }
    end
    let(:source) { "({{production}}) {{date}}." }

    it "drops the close with no element to bridge from" do
      expect(output).to eq "1971."
    end
  end

  context "with a bracketed group" do
    # The square-bracket pair balances as the parenthetical one does: an
    # absent element takes its brackets with it, never leaving a bare
    # "[]" or a stray "[" or "]" around the surviving text
    let(:fields) do
      { "a" => field_class[true, "A"],
        "b" => field_class[false, ""],
        "c" => field_class[true, "C"] }
    end

    context "around an absent element between two present ones" do
      let(:source) { "{{a}} [{{b}}]. {{c}}." }

      it "drops both brackets with the element" do
        expect(output).to eq "A C."
      end
    end

    context "around an absent element at the template's tail" do
      let(:fields) do
        { "a" => field_class[true, "2013–2014"],
          "b" => field_class[false, ""] }
      end
      let(:source) { "{{a}} [{{b}}]." }

      it "drops the terminator's close the body never opened" do
        expect(output).to eq "2013–2014."
      end
    end

    context "around a present element" do
      let(:fields) do
        { "a" => field_class[true, "A"],
          "b" => field_class[true, "B"],
          "c" => field_class[false, ""] }
      end
      let(:source) { "{{a}} [{{b}}]. {{c}}." }

      it "keeps the brackets" do
        expect(output).to eq "A [B]."
      end
    end
  end

  context "with slot names differing in case or underscores" do
    let(:fields) do
      { "componentpart" => field_class[true, "In: _A host_"],
        "date" => field_class[true, "1971"] }
    end
    let(:source) { "{{Component_Part}} {{date}}." }

    it "resolves them identically" do
      expect(output).to eq "In: _A host_ 1971."
    end
  end

  context "with a run of stacked separators" do
    let(:fields) do
      { "title" => field_class[true, "_A book_."],
        "production" => field_class[false, ""],
        "date" => field_class[true, "1971"] }
    end
    let(:source) { "{{title}}. {{production}} : {{date}}." }

    it "collapses the run into the sentence separator" do
      expect(output).to eq "_A book_. 1971."
    end
  end

  # The cleanup works in the profile's own characters: the Japanese pack
  # sets nothing after its fullwidth separators, so its stacks collapse
  # without a space and its empty pair is the fullwidth one
  describe "the Japanese punctuation profile" do
    let(:ja) { Relaton::Render::Iso690::I18n.load("ja") }
    let(:field_class) { Relaton::Render::Iso690::Template::Field }

    def evaluate(source, fields)
      described_class.new(source, i18n: ja).evaluate(fields)
    end

    it "collapses a stacked fullwidth run into the 句点" do
      out = evaluate("{{title}}。{{edition}}。{{date}}。",
                     { "title" => field_class[true, "規格"],
                       "edition" => field_class[false, ""],
                       "date" => field_class[true, "2020"] })
      expect(out).to eq "規格。2020。"
    end

    it "yields a 句点 before a 読点 to the 読点" do
      out = evaluate("{{title}}，{{date}}",
                     { "title" => field_class[true, "規格。"],
                       "date" => field_class[true, "2020"] })
      expect(out).to eq "規格，2020"
    end

    it "keeps a Latin initial's period before a 読点" do
      out = evaluate("{{title}}，{{date}}",
                     { "title" => field_class[true, "Smith, J."],
                       "date" => field_class[true, "2020"] })
      expect(out).to eq "Smith, J.，2020"
    end

    it "yields a 句点 after a fullwidth colon to the colon" do
      out = evaluate("{{production}}。{{date}}。",
                     { "production" => field_class[true, "出版地不明："],
                       "date" => field_class[true, "東京"] })
      expect(out).to eq "出版地不明：東京。"
    end

    it "drops an empty fullwidth pair" do
      out = evaluate("（{{series}}）{{date}}。",
                     { "series" => field_class[false, ""],
                       "date" => field_class[true, "規格"] })
      expect(out).to eq "規格。"
    end

    it "strips a space before a 読点" do
      out = evaluate("{{title}} {{date}}。",
                     { "title" => field_class[true, "規格"],
                       "date" => field_class[true, "，2020"] })
      expect(out).to eq "規格，2020。"
    end
  end
end

# The nesting-depth selection (relaton#748): the outermost group renders
# the pair its template wrote; a group inside another group renders the
# pack's nesting order at its depth - the JIS order (（） → ［］ → 〔〕)
# for the jis-ja punctuation.
RSpec.describe "nesting-depth pair selection" do
  let(:template_class) { Relaton::Render::Iso690::Template }
  let(:field_class) { template_class::Field }
  # The jis-ja punctuation declares the JIS nesting order
  # （） → ［］ → 〔〕; the Latin default nests its single ASCII pair.
  let(:ja_i18n) { Relaton::Render::Iso690::I18n.load("ja") }

  it "renders an inner group in the next pair of the order" do
    template = template_class.new("（{{series}}（{{seriesrun}}））", i18n: ja_i18n)
    fields = { "series" => field_class[true, "JIS製図シリーズ"],
               "seriesrun" => field_class[true, "JIS TR Z 0011:2020"] }
    expect(template.evaluate(fields)).to eq "（JIS製図シリーズ［JIS TR Z 0011:2020］）"
  end

  it "repeats the innermost declared pair past the declared depth" do
    template = template_class.new("（{{a}}（{{b}}〔{{c}}〕））", i18n: ja_i18n)
    fields = { "a" => field_class[true, "外"], "b" => field_class[true, "中"],
               "c" => field_class[true, "内"] }
    expect(template.evaluate(fields)).to eq "（外［中〔内〕］）"
  end

  it "keeps a single-level group in the pair the template wrote" do
    template = template_class.new("（{{series}}）", i18n: ja_i18n)
    fields = { "series" => field_class[true, "JIS製図シリーズ"] }
    expect(template.evaluate(fields)).to eq "（JIS製図シリーズ）"
  end
end
