# frozen_string_literal: true

# The supplement part of the hit sort key. It reads the supplement's `number`
# and `year`, which every pubid version answers. pubid removes the
# `supplement_number` and `supplement_year` aliases.
RSpec.describe Relaton::Cen::HitCollection do
  def supplement_key(ref)
    described_class.new(ref).send(:supplement_key, Relaton::Cen::Bibliography.parse(ref))
  end

  it "keys an amendment on its type, number and year" do
    expect(supplement_key("EN 13250:2000/A1:2005")).to eq %w[amendment 1 2005]
  end

  it "keys a consolidated amendment on its type, number and year" do
    expect(supplement_key("EN 285:2015+A1:2021")).to eq %w[amendment 1 2021]
  end

  it "keys a corrigendum without a number on its type and year" do
    expect(supplement_key("EN 13250:2000/AC:2002")).to eq ["corrigendum", "", "2002"]
  end

  it "keys a base document on empty strings" do
    expect(supplement_key("EN 13250:2000")).to eq ["", "", ""]
  end

  # The all-parts record (relaton-cen#12). The hits are real ones — a portal
  # row is its code and URL, and the item is what the scraper makes of the
  # code — so these examples make no request: `Scraper.parse_page` answers the
  # record of the hit it is given.
  describe "#to_all_parts" do
    def collection(*codes)
      described_class.new("EN 1090").tap do |c|
        codes.each { |code| c << Relaton::Cen::Hit.new({ code: code, url: "https://example.org/x" }, c) }
      end
    end

    # A hit's document, as the scraper builds it from the hit's code.
    def scraped_item(code)
      Relaton::Cen::ItemData.new(
        type: "standard",
        docidentifier: [Relaton::Cen::Docidentifier.new(content: code, type: "CEN", primary: true)],
        title: [Relaton::Bib::Title.new(content: "Execution of steel structures", language: "en", script: "Latn")],
      )
    end

    before { allow(Relaton::Cen::Scraper).to receive(:parse_page) { |hit| scraped_item hit.hit[:code] } }

    it "takes the lowest part as the series record and relates the others" do
      item = collection("EN 1090-3:2019", "EN 1090-1:2009", "EN 1090-2:2018").to_all_parts

      expect(item.docidentifier.first.content).to eq "EN 1090"
      expect(item.docidentifier.first.pubid.all_parts?).to be true
      expect(item.relation.select { |r| r.type == "partOf" }.map { |r| r.bibitem.docidentifier.first.content })
        .to eq ["EN 1090-2:2018", "EN 1090-3:2019"]
      instance = item.relation.detect { |r| r.type == "instanceOf" }
      expect(instance.bibitem.docidentifier.first.content).to eq "EN 1090-1:2009"
    end

    it "orders a compound part after the single-digit parts" do
      item = collection("EN 1325-10:2019", "EN 1325-2:2019", "EN 1325-1:2019").to_all_parts

      expect(item.relation.select { |r| r.type == "partOf" }.map { |r| r.bibitem.docidentifier.first.content })
        .to eq ["EN 1325-2:2019", "EN 1325-10:2019"]
    end

    it "keeps the parts of the year the query named" do
      item = collection("EN 1090-1:2009", "EN 1090-2:2018", "EN 1090-3:2018").to_all_parts("2018")

      expect(item.docidentifier.first.content).to eq "EN 1090"
      expect(item.relation.select { |r| r.type == "partOf" }.map { |r| r.bibitem.docidentifier.first.content })
        .to eq ["EN 1090-3:2018"]
    end

    it "ignores a hit that carries no part" do
      item = collection("EN 1090", "EN 1090-2:2018").to_all_parts

      expect(item.docidentifier.first.content).to eq "EN 1090"
      expect(item.relation.none? { |r| r.type == "partOf" }).to be true
    end

    it "answers nil when no hit carries a part" do
      expect(collection("EN 1090").to_all_parts).to be_nil
    end

    it "answers nil on an empty selection" do
      expect(collection.to_all_parts).to be_nil
    end
  end
end
