# frozen_string_literal: true

require "relaton/evs"

RSpec.describe Relaton::Evs::Scraper do
  # The data crawler (relaton-data-evs) enumerates the shop sitemap and
  # parses each page it already fetched, so parse_doc must read a page
  # exactly as parse_page does — the printed identifier off the page, the
  # source from the URL, the ext off the parsed id.
  let(:agent) { Relaton::Core::HttpAgent.new.tap { |a| a.user_agent_alias = "Mac Safari" } }
  let(:url) { "https://www.evs.ee/en/evs-en-18216-2026" }
  # The collection a hit reads its agent from; nothing else of it is used.
  let(:collection) { Struct.new(:agent).new(agent) }

  it "parses an already-fetched page like parse_page does",
     vcr: { cassette_name: "evs_en_18216_2026" } do
    doc = agent.get(url)
    from_doc = described_class.parse_doc(doc)
    hit = Relaton::Evs::Hit.new({ code: "EVS-EN 18216:2026", url: url }, collection)
    from_hit = described_class.parse_page(hit)

    expect(from_doc.docidentifier.map(&:content)).to eq(from_hit.docidentifier.map(&:content))
    expect(from_doc.docidentifier.find(&:primary).content).to eq("EVS-EN 18216:2026")
    expect(from_doc.source.first.content).to eq(url)
    expect(from_doc.ext.to_hash).to eq(from_hit.ext.to_hash)
    expect(from_doc.title.map(&:content)).to eq(from_hit.title.map(&:content))
  end

  it "reads the printed identifier off the page when no code is given",
     vcr: { cassette_name: "evs_en_18216_2026" } do
    item = described_class.parse_doc(agent.get(url))
    expect(item.docidentifier.find(&:primary).content).to eq("EVS-EN 18216:2026")
  end
end
