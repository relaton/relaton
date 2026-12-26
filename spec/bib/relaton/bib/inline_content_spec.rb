# frozen_string_literal: true

require "spec_helper"

# relaton#954: a title's content is Schema-defined mixed content
# (relaton-models TypedTitleString.content — Basicdoc BasicElement[0..*]).
# The model stores the sanitized markup string; InlineContent reads it back
# as the ordered text runs and typed inline elements a renderer needs.
RSpec.describe Relaton::Bib::InlineContent do
  let(:math) { "<math><mi>x</mi><mo>+</mo><mn>1</mn></math>" }
  let(:title_markup) do
    "Qualité — mesure de <stem type=\"MathML\">#{math}</stem> fin"
  end

  describe ".from_markup" do
    it "reads plain text as one text run" do
      ic = described_class.from_markup("Just a title")

      expect(ic.text).to eq ["Just a title"]
      expect(ic.nodes).to eq ["Just a title"]
      expect(ic).to be_plain
    end

    it "reads nil and empty content as no nodes" do
      expect(described_class.from_markup(nil).nodes).to eq []
      expect(described_class.from_markup("").nodes).to eq []
    end

    it "keeps a bare '<' as text" do
      expect(described_class.from_markup("x < 5 and a < b").nodes)
        .to eq ["x < 5 and a < b"]
    end

    it "returns a typed stem with its notation and verbatim markup" do
      ic = described_class.from_markup(title_markup)

      expect(ic.text).to eq ["Qualité — mesure de ", " fin"]
      expect(ic.stem.size).to eq 1
      stem = ic.stem.first
      expect(stem.type).to eq "MathML"
      expect(stem).to be_mathml
      expect(stem).not_to be_asciimath
      expect(stem).not_to be_latex
      expect(stem.content).to eq math
    end

    it "interleaves text runs and elements in document order" do
      ic = described_class.from_markup(title_markup)

      expect(ic.nodes.map { |n| n.is_a?(String) ? n : n.class.name }).to eq [
        "Qualité — mesure de ",
        "Relaton::Bib::InlineContent::Stem",
        " fin",
      ]
    end

    it "keeps several elements and text in the order they were written" do
      ic = described_class.from_markup(
        "a<em>e</em>b<stem type=\"AsciiMath\">x/y</stem>c<strong>s</strong>",
      )

      kinds = ic.nodes.map do |n|
        n.is_a?(String) ? n : n.class.name.split("::").last
      end
      expect(kinds).to eq %w[a Em b Stem c Strong]
      expect(ic.stem.first).to be_asciimath
    end

    it "reads nested elements recursively" do
      ic = described_class.from_markup(
        "<em>in <stem type=\"MathML\">#{math}</stem> title</em>",
      )

      em = ic.em.first
      expect(em.content).to eq "in <stem type=\"MathML\">#{math}</stem> title"
      inner = em.inline_content
      expect(inner.nodes.map { |n| n.is_a?(String) ? n : n.class.name }).to eq [
        "in ",
        "Relaton::Bib::InlineContent::Stem",
        " title",
      ]
      expect(inner.stem.first.content).to eq math
    end

    it "carries the stem block attribute" do
      ic = described_class.from_markup(
        '<stem type="LaTeX" block="true">x^2</stem>',
      )

      stem = ic.stem.first
      expect(stem).to be_latex
      expect(stem.block).to eq "true"
    end

    described_class::VOCABULARY.each do |name|
      it "reads <#{name}> as a typed #{name.capitalize} element" do
        markup = name == "br" ? "<br/>" : "<#{name}>x</#{name}>"
        ic = described_class.from_markup("a #{markup} b")

        element = ic.public_send(name).first
        expect(element).to be_a described_class.const_get(name.capitalize)
        expect(ic.nodes.map { |n| n.is_a?(String) ? n : n.class.name })
          .to include("Relaton::Bib::InlineContent::#{name.capitalize}")
      end
    end

    it "carries the reference attributes of fn, link, eref and xref" do
      ic = described_class.from_markup(
        '<fn reference="1">note</fn>' \
        '<link target="a1">here</link>' \
        '<eref cite-as="ISO 1:2020" target="b">ISO 1</eref>' \
        '<xref target="c">clause</xref>',
      )

      expect(ic.fn.first.reference).to eq "1"
      expect(ic.link.first.target).to eq "a1"
      expect(ic.eref.first.cite_as).to eq "ISO 1:2020"
      expect(ic.eref.first.target).to eq "b"
      expect(ic.xref.first.target).to eq "c"
    end
  end

  describe "Relaton::Bib::Title#inline_content" do
    it "reads the inline math out of a title's content" do
      title = Relaton::Bib::Title.new(content: title_markup)

      ic = title.inline_content
      expect(ic.stem.first.type).to eq "MathML"
      expect(ic.stem.first.content).to eq math
      expect(ic.nodes.map { |n| n.is_a?(String) ? n : n.class.name }).to eq [
        "Qualité — mesure de ",
        "Relaton::Bib::InlineContent::Stem",
        " fin",
      ]
    end

    it "keeps the stored content and the XML round-trip unchanged" do
      xml = "<bibdata><title type=\"main\" language=\"fra\">" \
            "#{title_markup}</title>" \
            "<docidentifier type=\"ISO\">ISO 1:2020</docidentifier></bibdata>"
      item = Relaton::Bib::Item.from_xml(xml)

      title = item.title.first
      expect(title.content).to eq title_markup
      expect(item.to_xml).to include(
        "<title type=\"main\" language=\"fra\">#{title_markup}</title>",
      )
    end

    it "reads the same view after a YAML round-trip" do
      title = Relaton::Bib::Title.new(
        type: "main", language: "fra", content: title_markup,
      )
      reloaded = Relaton::Bib::Title.from_hash(
        "type" => "main", "language" => "fra", "content" => title_markup,
      )

      expect(reloaded.content).to eq title.content
      expect(reloaded.inline_content.nodes.map(&:class))
        .to eq title.inline_content.nodes.map(&:class)
    end

    it "sees sanitized content (the markup the model actually stores)" do
      title = Relaton::Bib::Title.new(content: "a <script>x</script> b")

      expect(title.content).to eq "a x b"
      expect(title.inline_content.nodes).to eq ["a x b"]
    end

    it "is plain for a title built by from_string" do
      Relaton::Bib::Title.from_string("Quality management").each do |t|
        expect(t.inline_content).to be_plain
      end
    end

    it "works on the other marked-up localized strings too" do
      abstract = Relaton::Bib::Abstract.new(
        content: "<p>Equation <stem type=\"MathML\">#{math}</stem></p>",
      )

      p_block = abstract.inline_content.p.first
      expect(p_block.inline_content.stem.first.content).to eq math
    end
  end
end
