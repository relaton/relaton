# frozen_string_literal: true

require_relative "../spec_helper"
require "tmpdir"
require "fileutils"
require "relaton/bib"
require "relaton/org"

# relaton/relaton#680: renderers resolve unit names through the register at
# the document's publication date, so a document dated before a restructuring
# renders the name the unit had at that date; a document keeps denormalized
# names only as its fallback cache.
RSpec.describe "Dated unit name resolution in ISO 690 rendering (relaton#680)" do
  let(:dir) { Dir.mktmpdir("relaton-render-org") }
  let(:resolver) do
    Relaton::Org::Resolver.new(
      Relaton::Org::Query.new(Relaton::Org::Index.load(dir)),
    )
  end

  before do
    File.write(File.join(dir, "bipm-cctf.yaml"), <<~YAML)
      id: https://relaton.org/units/bipm/cctf
      sdo:
        ref: https://www.bipm.org
        name: BIPM
      kind:
        scheme: bipm
        concept: Consultative Committee
        shared: consultative-committee
        duration: standing
      identifiers:
        - scheme: bipm-cc
          notation: CCTF
          canonical: true
          valid:
            from: "1997-01-01"
        - scheme: bipm-cc
          notation: CCDS
          valid:
            to: "1996-12-31"
      names:
        - language: en
          text: Consultative Committee for the Definition of the Second
          valid:
            to: "1996-12-31"
        - language: fr
          text: "Comité consultatif pour la définition de la seconde"
          valid:
            to: "1996-12-31"
        - language: en
          text: Consultative Committee for Time and Frequency
          valid:
            from: "1997-01-01"
        - language: fr
          text: "Comité consultatif du temps et des fréquences"
          valid:
            from: "1997-01-01"
      status:
        - status: active
          certainty: stated
    YAML
  end

  after { FileUtils.remove_entry(dir) }

  def bibitem(published_date:, notation: "CCTF", cached_name: "Cached Committee Name")
    Relaton::Bib::Item.from_xml(<<~XML)
      <bibitem type="report">
        <title language="en" format="text/plain">Atomic time scales</title>
        <date type="published"><on>#{published_date}</on></date>
        <contributor>
          <role type="author"/>
          <organization>
            <name>BIPM</name>
            <subdivision type="committee">
              <name>#{cached_name}</name>
              <unitRef ref="https://relaton.org/units/bipm/cctf" scheme="bipm-cc" notation="#{notation}"/>
            </subdivision>
          </organization>
        </contributor>
      </bibitem>
    XML
  end

  it "renders the pre-renaming unit name for a document dated before 1997" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "1995-06-01"),
      unit_resolver: resolver,
    )
    expect(rendered).to eq(
      "BIPM, CONSULTATIVE COMMITTEE FOR THE DEFINITION OF THE SECOND. " \
      "_Atomic time scales_. 1995.",
    )
  end

  it "renders the post-renaming unit name for a document dated after 1997" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "2020-03-15"),
      unit_resolver: resolver,
    )
    expect(rendered).to eq(
      "BIPM, CONSULTATIVE COMMITTEE FOR TIME AND FREQUENCY. " \
      "_Atomic time scales_. 2020.",
    )
  end

  it "preserves mixed case under styles with org_upcase off" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "1995-06-01"),
      style: "chicago",
      unit_resolver: resolver,
    )
    expect(rendered).to include(
      "Consultative Committee for the Definition of the Second",
    )
  end

  it "selects the unit name matching the render language" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "1995-06-01"),
      lang: "fr",
      unit_resolver: resolver,
    )
    expect(rendered).to include(
      "COMITÉ CONSULTATIF POUR LA DÉFINITION DE LA SECONDE",
    )
  end

  it "falls back to the subdivision's cached name when the unit is unresolved" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "2020-01-01", notation: "UNKNOWN", cached_name: "Legacy Cache Name"),
      unit_resolver: resolver,
    )
    expect(rendered).to include("LEGACY CACHE NAME")
  end

  it "leaves rendering untouched when no unit_resolver is supplied" do
    rendered = Relaton::Render::Iso690::Renderer.render(
      bibitem(published_date: "1995-06-01"),
    )
    expect(rendered).to start_with("BIPM.")
    expect(rendered).not_to include("Cached Committee Name")
  end
end
