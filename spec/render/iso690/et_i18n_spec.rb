# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"

RSpec.describe Relaton::Render::Iso690::I18n do
  it "loads the Estonian declarations without falling back to en" do
    i18n = nil
    expect { i18n = described_class.load("et") }.not_to output.to_stderr
    expect(i18n.lang).to eq("et")
    expect(i18n.label("and")).to eq("ja")
    expect(i18n.label("oxford_comma")).to eq("")
    expect(i18n.label("viewed")).to eq("vaadatud")
    expect(i18n.label("available_from")).to eq("Kättesaadav:")
    expect(i18n.label("ed")).to eq("toim.")
    expect(i18n.label("month_1")).to eq("jaanuar")
    expect(i18n.label("month_12")).to eq("detsember")
  end

  it "renders a serial citation with Estonian locality labels" do
    item = Relaton::Bib::Item.from_xml(<<~XML)
      <bibitem type="article">
        <title>Standardimise alused</title>
        <contributor><role type="author"/><person><name><surname>Tamm</surname><forename>Mari</forename></name></person></contributor>
        <extent>
          <locality type="volume"><referenceFrom>4</referenceFrom></locality>
          <locality type="issue"><referenceFrom>2</referenceFrom></locality>
          <locality type="page"><referenceFrom>10</referenceFrom><referenceTo>18</referenceTo></locality>
        </extent>
        <date type="published"><on>2025</on></date>
      </bibitem>
    XML

    expect(Relaton::Render::Iso690::Renderer.render(item, lang: "et"))
      .to end_with("2025. kd. 4, nr. 2, lk. 10–18.")
  end
end
