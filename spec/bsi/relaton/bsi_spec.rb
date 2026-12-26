# frozen_string_literal: true


RSpec.describe Relaton::Bsi do
  it "has a version number" do
    expect(Relaton::VERSION).not_to be nil
  end

  it "returs grammar hash" do
    hash = Relaton::Bsi.grammar_hash
    expect(hash).to be_instance_of String
    expect(hash.size).to eq 32
  end

  it "gets code" do
    VCR.use_cassette "bs_en_iso_8848" do
      file = "fixtures/bs_en_iso_8848.xml"
      bib = Relaton::Bsi::Bibliography.get("BS EN ISO 8848", nil, {})
      xml = bib.to_xml bibdata: true
      write_file file, xml
      expect(xml).to be_xml_equivalent_to read_xml(file)
      schema = Relaxng.new "../../grammar/relaton-bsi-compile.rng"
      errors = schema.validate file
      expect(errors).to eq []
    end
  end

  it "gets code and year" do
    VCR.use_cassette "bs_en_iso_8848" do
      file = "fixtures/bs_en_iso_8848_2021.xml"
      bib = Relaton::Bsi::Bibliography.get("BS EN ISO 8848", "2021", {})
      xml = bib.to_xml bibdata: true
      write_file file, xml
      expect(xml).to be_xml_equivalent_to read_xml(file)
    end
  end

  it "gets a parsed pubid (relaton#205)" do
    VCR.use_cassette "bs_en_iso_19011_2018" do
      pubid = Pubid::Bsi::Identifier.parse "BS EN ISO 19011:2018"
      hash = pubid.to_hash
      expect do
        bib = Relaton::Bsi::Bibliography.get pubid
        expect(bib.docidentifier.first.content).to eq "BS EN ISO 19011:2018"
      end.to output(/\(BS EN ISO 19011:2018\) Found/).to_stderr_from_any_process
      expect(pubid.to_hash).to eq hash
    end
  end

  it "wipe out trailing ' - TC'" do
    VCR.use_cassette "bs_en_iso_19011_2018" do
      bib = Relaton::Bsi::Bibliography.get("BS EN ISO 19011:2018")
      expect(bib.docidentifier.first.content).to eq "BS EN ISO 19011:2018"
    end
  end

  it "gets code without rest suffix" do
    VCR.use_cassette "bs_5266_1" do
      bib = Relaton::Bsi::Bibliography.get("BS 5266-1")
      expect(bib.docidentifier.first.content).to eq "BS 5266-1"
    end
  end

  it "code with corrigendum" do
    VCR.use_cassette "pas_2035_2030_2019_a1_2022" do
      bib = Relaton::Bsi::Bibliography.get("PAS 2035/2030:2019+A1:2022")
      expect(bib.docidentifier.first.content).to eq "PAS 2035/2030:2019+A1:2022"
      expect(bib.ext.doctype.content).to eq "publicly-available-specification"
    end
  end

  it "drops corrigendum" do
    VCR.use_cassette "pas_2031_2019" do
      bib = Relaton::Bsi::Bibliography.get("PAS 2031:2019")
      expect(bib.docidentifier.first.content).to eq "PAS 2031:2019"
      expect(bib.ext.doctype.content).to eq "publicly-available-specification"
    end
  end

  it "gets code and year in code" do
    VCR.use_cassette "bs_en_iso_8848" do
      file = "fixtures/bs_en_iso_8848_2021.xml"
      bib = Relaton::Bsi::Bibliography.get("BS EN ISO 8848:2021")
      xml = bib.to_xml bibdata: true
      write_file file, xml
      expect(xml).to be_xml_equivalent_to read_xml(file)
    end
  end

  it "gets PAS" do
    VCR.use_cassette "pas_2050_2011" do
      bib = Relaton::Bsi::Bibliography.get "PAS 2050:2011"
      expect(bib.docidentifier[0].content).to eq "PAS 2050:2011"
      expect(bib.ext.doctype.content).to eq "publicly-available-specification"
    end
  end

  it "gets Flex", vcr: { cassette_name: "flex_0" } do
    bib = Relaton::Bsi::Bibliography.get "BSI Flex 0"
    expect(bib.docidentifier[0].content).to eq "BSI Flex 0 v2.0"
    expect(bib.ext.doctype.content).to eq "flex-standard"
  end

  it "BS EN ISO 9001" do
    VCR.use_cassette "bs_en_iso_9001" do
      bib = Relaton::Bsi::Bibliography.get "BS EN ISO 9001"
      expect(bib.docidentifier[0].content).to eq "BS EN ISO 9001"
    end
  end

  it "BS EN ISO 14044:2006+A2" do
    VCR.use_cassette "bs_en_iso_14044_2006_a2" do
      bib = Relaton::Bsi::Bibliography.get "BS EN ISO 14044:2006+A2"
      expect(bib.docidentifier[0].content).to eq "BS EN ISO 14044:2006+A2:2020"
    end
  end

  it "BS 8000-0" do
    VCR.use_cassette "bs_8000_0" do
      bib = Relaton::Bsi::Bibliography.get "BS 8000-0"
      expect(bib.docidentifier[0].content).to eq "BS 8000-0"
    end
  end

  it "warns when year is wrong" do
    VCR.use_cassette "wrong_year" do
      expect { Relaton::Bsi::Bibliography.get("BS EN ISO 8848", "2018", {}) }
        .to output(%r{matches found for `2022`, `2021`, `2017`})
        .to_stderr_from_any_process
    end
  end

  # A well-formed id that the catalogue does not have. This used to say
  # "BS NOT FOUND", which is not an identifier at all -- a malformed reference
  # now raises (see bibliography_spec.rb), so it cannot stand for "absent".
  it "return nil when reference not found" do
    VCR.use_cassette "not_found" do
      result = Relaton::Bsi::Bibliography.get "BS 99999"
      expect(result).to be_nil
    end
  end

  it "fetch hits" do
    VCR.use_cassette "hits" do
      hit_collection = Relaton::Bsi::Bibliography.search("BS EN ISO 8848")
      expect(hit_collection.fetched).to be false
      expect(hit_collection.fetch).to be_instance_of Relaton::Bsi::HitCollection
      expect(hit_collection.fetched).to be true
      expect(hit_collection.first).to be_instance_of Relaton::Bsi::Hit
      expect(hit_collection.to_s).to eq(
        "<Relaton::Bsi::HitCollection:"\
        "#{format('%<id>#.14x', id: hit_collection.object_id << 1)} " \
        "@ref=BS EN ISO 8848 @fetched=true>",
      )
    end
  end

  it "return string of hit" do
    VCR.use_cassette "hits" do
      hits = Relaton::Bsi::Bibliography.search("BS EN ISO 8848").fetch
      expect(hits.first.to_s).to eq(
        "<Relaton::Bsi::Hit:#{format('%<id>#.14x', id: hits.first.object_id << 1)} " \
        '@reference="BS EN ISO 8848" @fetched="true" @docidentifier="BS EN ISO 8848:2022">',
      )
    end
  end

  it "document with multiple ICS" do
    VCR.use_cassette "bs_202000_2020" do
      bib = Relaton::Bsi::Bibliography.get "BS 202000:2020"
      expect(bib.docidentifier[0].content).to eq "BS 202000:2020"
      expect(bib.ext.ics[0].code).to eq "01.120"
      expect(bib.ext.ics[1].code).to eq "03.100.70"
    end
  end

  context "fetch Expert commentary" do
    it "full type name", vcr: { cassette_name: "excomm_full" } do
      bib = Relaton::Bsi::Bibliography.get "BS 7273-4:2015+A1:2021 Expert commentary"
      expect(bib.docidentifier[0].content).to eq "BS 7273-4:2015+A1:2021 ExComm"
    end

    it "full type name from a parsed pubid (relaton#205)", vcr: { cassette_name: "excomm_full" } do
      # pubid prints "Expert Commentary"; the portal text must still be "Ex".
      pubid = Pubid::Bsi::Identifier.parse "BS 7273-4:2015+A1:2021 Expert commentary"
      # The cassette matches on the URI only, so pin the search text itself.
      expect(Relaton::Bsi::HitCollection).to receive(:search)
        .with("BS 7273-4:2015+A1:2021 Ex", anything).and_call_original
      bib = Relaton::Bsi::Bibliography.get pubid
      expect(bib.docidentifier[0].content).to eq "BS 7273-4:2015+A1:2021 ExComm"
    end

    it "short type name", vcr: { cassette_name: "excomm_short" } do
      bib = Relaton::Bsi::Bibliography.get "BS EN ISO 13485 ExComm"
      expect(bib.docidentifier[0].content).to eq "BS EN ISO 13485 Expert Commentary"
    end

    # relaton-bsi#22: BSI prints this Expert Commentary's code without a year,
    # so a dated query cannot match it — the message names what was found.
    it "names the undated match for a dated query", vcr: { cassette_name: "excomm_short" } do
      expect do
        expect(Relaton::Bsi::Bibliography.get("BS EN ISO 13485:2016 ExComm")).to be_nil
      end.to output(
        /There was no match for `2016`, though there were matches found for `BS EN ISO 13485 Expert Commentary`/,
      ).to_stderr_from_any_process
    end
  end

  it "could not access site" do
    index = double "algolia index"
    client = double "algolia client", init_index: index
    expect(index).to receive(:search).and_raise Algolia::AlgoliaUnreachableHostError
    expect(Algolia::Search::Client).to receive(:new).and_return client
    # expect(Relaton::Bsi::Scraper::Client).to receive(:query).and_raise
    expect do
      Relaton::Bsi::Bibliography.search "BS EN ISO 8848"
    end.to raise_error Relaton::RequestError
  end
end

RSpec.describe "the Pages index contract" do
  # The CLI's index site generator resolves Relaton::Bsi::INDEXFILE when a
  # data repository publishes; the constant IS the fleet contract
  # (relaton-data-bsi serves index-v2).
  it "names the machine index the data repository serves" do
    expect(Relaton::Bsi::INDEXFILE).to eq("index-v2")
  end
end
