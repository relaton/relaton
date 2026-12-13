# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton"

# relaton#593: the library-level bibdata reader. `Relaton.parse_bibdata`
# parses a bibdata/bibitem and dispatches it to the flavor processor its
# first docidentifier names — no consumer needs the Cli layer for it.
RSpec.describe "Relaton.parse_bibdata" do
  let(:ns) { "https://open.ribose.com/relaton-xml" }

  def bibdata(docid, attrs: "")
    <<~XML
      <bibdata #{attrs} type="standard">
        <fetched>2019-08-21</fetched>
        <title type="main" format="text/plain">Date and time</title>
        #{docid}
        <date type="published"><on>2018-10-17</on></date>
      </bibdata>
    XML
  end

  it "answers the flavor's item, picked by the docidentifier type" do
    xml = bibdata('<docidentifier primary="true" type="CC">CC 18001</docidentifier>',
                  attrs: %(xmlns="#{ns}"))
    item = Relaton.parse_bibdata(xml)
    expect(item).to be_a Relaton::Calconnect::ItemData
    expect(item.docidentifier.first.content).to eq "CC 18001"
    expect(item.title.first.content).to eq "Date and time"
  end

  it "answers a plain item for a type no processor claims" do
    xml = bibdata('<docidentifier type="NOSUCH">NOSUCH 1</docidentifier>')
    expect(Relaton.parse_bibdata(xml)).to be_instance_of Relaton::Bib::ItemData
  end

  it "answers nil for nil, an empty or a malformed source" do
    expect(Relaton.parse_bibdata(nil)).to be_nil
    expect(Relaton.parse_bibdata("")).to be_nil
    expect(Relaton.parse_bibdata("<bibdata><title>")).to be_nil
  end

  it "lets an error that is not an unreadable source surface" do
    # Only the parse failure is "unreadable": a non-string argument is a
    # caller bug, and an error the model or a processor raises is a bug —
    # neither may degrade to a nil bibdata.
    expect { Relaton.parse_bibdata(Object.new) }.to raise_error(StandardError)
    expect(Relaton::Bib::Item).to receive(:from_xml).and_raise("model bug")
    expect do
      Relaton.parse_bibdata(bibdata('<docidentifier type="NOSUCH">N 1</docidentifier>'))
    end.to raise_error(RuntimeError, "model bug")
  end

  it "parses a YAML hash through the flavor's ext" do
    item = Relaton.parse_bibdata_from_yaml(
      "ext" => { "flavor" => "iso" },
      "docidentifier" => [{ "content" => "ISO 8601-1:2019", "type" => "ISO" }],
      "title" => { "content" => "Date and time" },
    )
    expect(item).to be_a Relaton::Iso::ItemData
    expect(item.docidentifier.first.content).to eq "ISO 8601-1:2019"
  end

  it "parses a YAML hash by the docidentifier type when no ext names a flavor" do
    expect(Relaton.parse_bibdata_from_yaml(
      "docidentifier" => [{ "content" => "ISO 8601-1:2019", "type" => "ISO" }],
    )).to be_a Relaton::Iso::ItemData
    expect(Relaton.parse_bibdata_from_yaml(nil)).to be_nil
  end

  it "answers the plain item when the flavor has no YAML override" do
    # A processor that implements no from_yaml (Calconnect parses YAML
    # through hash_to_bib only) raises the abstract-class RuntimeError,
    # and the reader falls back to the plain item — the Cli convertor's
    # own long-standing fallback.
    expect(Relaton.parse_bibdata_from_yaml(
      "ext" => { "flavor" => "calconnect" },
      "docidentifier" => [{ "content" => "CC 18001", "type" => "CC" }],
    )).to be_instance_of Relaton::Bib::ItemData
  end

  it "answers a Bibdata without the Cli layer loaded" do
    # The whole point of #593: a library consumer reads a bibdata without
    # ever loading relaton/cli. This suite does not load it.
    expect(defined?(Relaton::Cli)).to be_nil
    bib = Relaton::Bibdata.from_xml(
      bibdata('<docidentifier type="CC">CC 18001</docidentifier>'),
    )
    expect(bib).to be_a Relaton::Bibdata
    expect(bib.docidentifier).to eq "CC 18001"
  end

  it "keeps the Cli layer out of the reader's dependencies" do
    src = File.read File.expand_path("../../lib/relaton/bibdata_parser.rb", __dir__)
    expect(src).not_to match(/Relaton::Cli|relaton\/cli/)
    expect(src).not_to match(/Nokogiri|nokogiri/)
  end
end
