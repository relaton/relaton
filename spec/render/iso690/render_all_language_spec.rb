require_relative "../spec_helper"
require "relaton/bib"

RSpec.describe "render_all per-item language" do
  let(:collection) do
    <<~XML
      <references>
        <bibitem type="standard" id="ja1">
          <title type="main" language="ja">規格の参照方法</title>
          <docidentifier type="JIS">JIS Z 8401</docidentifier>
          <language>ja</language>
          <script>Jpan</script>
        </bibitem>
        <bibitem type="standard" id="en1">
          <title type="main" language="en">English standard title</title>
          <docidentifier type="ISO">ISO 1234</docidentifier>
          <language>en</language>
          <script>Latn</script>
        </bibitem>
      </references>
    XML
  end

  it "renders each reference in its own language within a ja document" do
    general = Relaton::Render::General.new(language: "ja")
    ret = general.render_all(collection)
    expect(ret["ja1"][:formattedref]).to include("規格の参照方法")
    expect(ret["ja1"][:formattedref]).not_to match(/English standard title/)
    expect(ret["en1"][:formattedref]).to include("English standard title")
  end

  # The volume and the issue of a serial part join with the separator the
  # language pack declares: a comma and a space in the Latin packs, the
  # JIS 読点 with no space after it (relaton#730 — the pack decides, and
  # the script of a label decides nothing)
  it "joins a serial part's volume and issue with the locale's separator" do
    item = Relaton::Bib::Item.from_xml(<<~XML)
      <bibitem type="article">
        <title>A journal paper</title>
        <contributor><role type="author"/><person><name><surname>Smith</surname><forename>Jane</forename></name></person></contributor>
        <extent>
          <locality type="volume"><referenceFrom>8</referenceFrom></locality>
          <locality type="issue"><referenceFrom>1</referenceFrom></locality>
          <locality type="page"><referenceFrom>32</referenceFrom><referenceTo>36</referenceTo></locality>
        </extent>
        <date type="published"><on>2020</on></date>
      </bibitem>
    XML

    expect(Relaton::Render::Iso690::Renderer.render(item, lang: "en"))
      .to end_with("2020. vol. 8, no. 1, pp. 32–36.")
    expect(Relaton::Render::Iso690::Renderer.render(item, lang: "ja"))
      .to end_with("2020. 巻8，1号，32～36頁.")
  end

  it "falls back to the document language for items without one" do
    no_lang = collection.sub("<language>en</language>\n          <script>Latn</script>", "")
    general = Relaton::Render::General.new(language: "ja")
    ret = general.render_all(no_lang)
    expect(ret["en1"][:formattedref]).to include("English standard title")
  end
end
