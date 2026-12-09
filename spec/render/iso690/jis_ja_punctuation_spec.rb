# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"

# The Japanese citation punctuation, byte for byte: the JIS Z 8301:2019
# profile the ja pack declares. Every expectation here is a census byte
# taken from the standard's own text — ，U+FF0C is the 読点 (4,638
# occurrences there, 、U+3001 in none, being the 公用文 form), ～U+FF5E is
# the range (36, 〜U+301C in none), and no ASCII space stands beside a
# fullwidth separator. A separator the engine joins with comes from the
# pack: the rules hold no punctuation of their own.
RSpec.describe "the JIS ja citation punctuation" do
  def render(xml, style: "jis-ja")
    model = Relaton::Bib::Item.from_xml(xml)
    opts = { style: style, lang: "ja", script: "Jpan" }
    Relaton::Render::Iso690::Renderer.render(model, **opts)
  end

  let(:pack) { Relaton::Render::Iso690::I18n.load("ja") }

  # A creator list, an extent, a production: every rendering the profile's
  # separators reach
  let(:renderings) do
    [
      render(<<~XML),
        <bibitem type="book">
          <title type="main" language="ja">日本語の本</title>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <contributor><role type="author"/><person><name><completename>鈴木花子</completename></name></person></contributor>
          <contributor><role type="author"/><person><name><completename>佐藤一郎</completename></name></person></contributor>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      render(<<~XML),
        <bibitem type="article">
          <title type="main" language="ja">論文</title>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <extent>
            <locality type="volume"><referenceFrom>8</referenceFrom></locality>
            <locality type="issue"><referenceFrom>1</referenceFrom></locality>
            <locality type="page"><referenceFrom>32</referenceFrom><referenceTo>36</referenceTo></locality>
          </extent>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      render(<<~XML),
        <bibitem type="book">
          <title type="main" language="ja">本</title>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <place><city>東京</city><country>日本</country></place>
          <contributor><role type="publisher"/><organization><name>出版社</name></organization></contributor>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
    ]
  end

  describe "the declared profile" do
    it "declares the 読点 of JIS Z 8301, not the 公用文 comma" do
      expect(pack.punctuation.comma.ord).to eq 0xFF0C
      expect(pack.punctuation.comma).to eq "，"
    end

    it "declares the range of JIS Z 8301, not the wave dash" do
      expect(pack.label("date_range").ord).to eq 0xFF5E
      expect(pack.label("date_range")).to eq "～"
    end

    it "declares the fullwidth sentence punctuation" do
      expect(pack.punctuation.period).to eq "。"
      expect(pack.punctuation.colon).to eq "："
      expect(pack.punctuation.open_paren).to eq "（"
      expect(pack.punctuation.close_paren).to eq "）"
    end

    # A fullwidth separator takes no space after it: the serial separator
    # the pack renders is its comma alone, ", " being the Latin packs'
    it "declares no space after a separator" do
      expect(pack.punctuation.separator_space).to eq ""
      expect(pack.punctuation.serial_separator).to eq "，"
      expect(pack.punctuation.sentence_separator).to eq "。"
    end

    it "declares the 引用符 and the bracket pairs of the profile" do
      expect(pack.punct).to include(
        "open-quote" => "“", "close-quote" => "”",
        "open-square" => "［", "close-square" => "］",
        "open-tortoise" => "〔", "close-tortoise" => "〕"
      )
    end

    # 10.3.1 cites a standard's title in ［］, with （） inside it: the
    # pairs nest paren, square, tortoise
    it "nests the pairs paren, square, tortoise" do
      expect(%w[open-paren open-square open-tortoise]
        .map { |role| pack.punct_fetch(role, nil) })
        .to eq %w[（ ［ 〔]
      expect(%w[close-paren close-square close-tortoise]
        .map { |role| pack.punct_fetch(role, nil) })
        .to eq %w[） ］ 〕]
    end
  end

  describe "a creator list" do
    it "joins the names with the 読点, no space after it" do
      expect(renderings[0])
        .to eq "山田太郎，鈴木花子，佐藤一郎_日本語の本_。出版地不明：2020"
    end
  end

  describe "an extent" do
    it "joins the locality groups with the 読点" do
      expect(renderings[1])
        .to eq "山田太郎。論文。2020，巻8，1号，32～36頁"
    end

    it "joins a book-family volume and page as every group does" do
      out = render(<<~XML)
        <bibitem type="inbook">
          <title type="main" language="ja">章</title>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <extent>
            <locality type="volume"><referenceFrom>3</referenceFrom></locality>
            <locality type="page"><referenceFrom>19</referenceFrom></locality>
          </extent>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to end_with "2020。巻3，19頁"
    end
  end

  describe "a date range" do
    it "renders the inclusive range of the profile" do
      out = render(<<~XML)
        <bibitem type="serial">
          <title type="main" language="ja">規格集</title>
          <date type="published"><from>2020</from><to>2022</to></date>
        </bibitem>
      XML
      expect(out).to eq "規格集。2020～2022"
    end
  end

  describe "the production" do
    it "joins the place and the publisher with the colon, no space after it" do
      expect(renderings[2]).to eq "山田太郎_本_。東京，日本：出版社。2020"
    end
  end

  describe "a role marker and a series run" do
    it "closes a role marker in the fullwidth pair, tight against the list" do
      out = render(<<~XML)
        <bibitem type="book">
          <title type="main" language="ja">編集物</title>
          <contributor><role type="editor"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <contributor><role type="editor"/><person><name><completename>鈴木花子</completename></name></person></contributor>
          <series><title type="main" language="ja">講演集</title></series>
          <edition>3</edition>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out)
        .to eq "山田太郎，鈴木花子（編）_編集物_。第3版。（講演集）。出版地不明：2020"
    end

    # A series run is a parenthetical within the reference's own
    # parenthetical group, both in the profile's pair
    it "closes a series run in the fullwidth pair, no space before it" do
      out = render(<<~XML)
        <bibitem type="article">
          <title type="main" language="ja">論文</title>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <series><title type="main" language="ja">講演集</title><run>第2版</run></series>
          <extent>
            <locality type="page"><referenceFrom>1</referenceFrom><referenceTo>9</referenceTo></locality>
          </extent>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "山田太郎。論文。講演集（第2版）。2020，1～9頁"
    end
  end

  describe "a quoted, nested title" do
    # 10.3.1's own form: a designation, its title in ［］, a parenthetical
    # inside the title, and the 読点 as the title's own comma
    it "carries the title's punctuation through untouched" do
      out = render(<<~XML)
        <bibitem type="standard">
          <title type="main" language="ja">［製品の幾何特性仕様（GPS）－用語，定義及び表面性状パラメータ］</title>
          <docidentifier type="JIS">JIS B 0601</docidentifier>
        </bibitem>
      XML
      expect(out).to eq "<span class='stddocTitle'>" \
                        "［製品の幾何特性仕様（GPS）－用語，定義及び表面性状パラメータ］" \
                        "</span>"
    end

    it "carries the 引用符 through a quoted title" do
      out = render(<<~XML)
        <bibitem type="standard">
          <title type="main" language="ja">“用語”の定義</title>
          <docidentifier type="JIS">JIS B 0601</docidentifier>
        </bibitem>
      XML
      expect(out).to eq "<span class='stddocTitle'>“用語”の定義</span>"
    end
  end

  describe "the terminator" do
    it "ends a sentence with the 句点 and no space after it" do
      out = render(<<~XML)
        <bibitem type="serial">
          <title type="main" language="ja">規格集</title>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "規格集。2020"
    end

    # The style declares the entry-final 句点: a reference list entry in
    # this style ends with it, never with a Latin period
    it "terminates a reference list entry with the 句点" do
      general = Relaton::Render::General.new(style: "jis-ja", language: "ja",
                                             script: "Jpan")
      ret = general.render_all(<<~XML)
        <references>
          <bibitem type="serial" id="s1">
            <title type="main" language="ja">規格集</title>
            <date type="published"><on>2020</on></date>
            <language>ja</language><script>Jpan</script>
          </bibitem>
        </references>
      XML
      expect(ret["s1"][:formattedref]).to eq "規格集。2020。"
    end

    it "leaves a Latin-template style rendering ja on its own terminator" do
      general = Relaton::Render::General.new(style: "author-date",
                                             language: "ja")
      ret = general.render_all(<<~XML)
        <references>
          <bibitem type="serial" id="s1">
            <title type="main" language="ja">規格集</title>
            <date type="published"><on>2020</on></date>
            <language>ja</language><script>Jpan</script>
          </bibitem>
        </references>
      XML
      expect(ret["s1"][:formattedref]).to eq "_規格集_. 2020."
    end
  end

  describe "the profile's invariants over every rendering" do
    let(:fullwidth) { /[。，：；（）［］〔〕“”]/ }

    it "carries no 公用文 comma and no wave dash" do
      renderings.each do |out|
        expect(out).not_to include("、")
        expect(out).not_to include("〜")
      end
    end

    it "puts no space beside a fullwidth separator" do
      spaced = Regexp.new("\\s#{fullwidth}|#{fullwidth}\\s")
      renderings.each do |out|
        expect(out.scan(spaced)).to be_empty
      end
    end

    it "keeps a Latin initial's period before the 読点" do
      out = render(<<~XML)
        <bibitem type="article">
          <title type="main" language="ja">論文</title>
          <contributor><role type="author"/><person><name><surname>Smith</surname><forename>J.</forename></name></person></contributor>
          <contributor><role type="author"/><person><name><completename>山田太郎</completename></name></person></contributor>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "Smith J.，山田太郎。論文。2020"
    end
  end
describe "the CJK name form" do
    it "joins a Japanese surname and given name with the fullwidth space" do
      out = render(<<~XML)
        <bibitem type="book">
          <title type="main" language="ja">日本語の本</title>
          <contributor><role type="author"/><person><name><surname>山田</surname><forename>太郎</forename></name></person></contributor>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "山田　太郎_日本語の本_。出版地不明：2020"
    end

    # The form follows the style, not the name's origin: a Chinese name
    # cited in a Japanese citation takes the Japanese join
    it "gives a Chinese name the Japanese form in a Japanese citation" do
      out = render(<<~XML)
        <bibitem type="book">
          <title type="main" language="ja">中文の本</title>
          <contributor><role type="author"/><person><name><surname>袁</surname><forename>训来</forename></name></person></contributor>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "袁　训来_中文の本_。出版地不明：2020"
    end

    it "never reduces a CJK given name to an initial" do
      out = render(<<~XML)
        <bibitem type="inbook">
          <title type="main" language="ja">章</title>
          <contributor><role type="author"/><person><name><surname>山田</surname><forename>太郎</forename></name></person></contributor>
          <extent>
            <locality type="volume"><referenceFrom>3</referenceFrom></locality>
            <locality type="page"><referenceFrom>19</referenceFrom></locality>
          </extent>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to include "山田　太郎。"
      expect(out).not_to include "太."
      expect(out).not_to include "山田太郎"
    end
  end

end
