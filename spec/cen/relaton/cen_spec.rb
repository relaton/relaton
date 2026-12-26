# frozen_string_literal: true

RSpec.describe Relaton::Cen do
  it "has a version number" do
    expect(Relaton::VERSION).not_to be nil
  end

  it "retunrs grammar hash" do
    hash = Relaton::Cen.grammar_hash
    expect(hash).to be_instance_of String
    expect(hash.size).to eq 32
  end

  it "gets code" do
    VCR.use_cassette "cen_iso_ts_21003_7" do
      file = "fixtures/bibdata.xml"
      bib = Relaton::Cen::Bibliography.get "CEN ISO/TS 21003-7"
      xml = bib.to_xml bibdata: true
      write_file file, xml
      expect(xml).to be_xml_equivalent_to read_xml(file)
      schema = Relaxng.new "../../grammar/relaton-cen-compile.rng"
      errors = schema.validate file
      expect(errors).to eq []
    end
  end

  it "get document with subcommittee" do
    VCR.use_cassette "subcommittee" do
      bib = Relaton::Cen::Bibliography.get "EN 10160:1999"
      expect(bib.contributor[0].organization.subdivision[1].name[0].content).to eq(
        "Test methods for steel (other than chemical analysis)",
      )
    end
  end

  it "get EN", vcr: "en_13306" do
    expect do
      bib = Relaton::Cen::Bibliography.get "EN 13306"
      expect(bib.docidentifier[0].content).to eq "EN 13306"
    end.to output(/Found: `EN 13306`/).to_stderr_from_any_process
  end

  it "get ENV", vcr: "env_1993_1_1" do
    bib = Relaton::Cen::Bibliography.get "ENV 1613:1995"
    expect(bib.docidentifier[0].content).to eq "ENV 1613:1995"
  end

  it "get CWA", vcr: "cwa_14050_21_2000" do
    bib = Relaton::Cen::Bibliography.get "CWA 14050-21:2000"
    expect(bib.docidentifier[0].content).to eq "CWA 14050-21:2000"
  end

  it "get HD", vcr: "hd_1215_2_1988" do
    bib = Relaton::Cen::Bibliography.get "HD 1215-2:1988"
    expect(bib.docidentifier[0].content).to eq "HD 1215-2:1988"
  end

  it "get CR", vcr: "cr_12101_5_2000" do
    bib = Relaton::Cen::Bibliography.get "CR 12101-5:2000"
    expect(bib.docidentifier[0].content).to eq "CR 12101-5:2000"
  end

  it "keeep year", vcr: "en_13306" do
    expect do
      bib = Relaton::Cen::Bibliography.get "EN 13306", nil, keep_year: true
      expect(bib.docidentifier[0].content).to eq "EN 13306:2017"
    end.to output(/Found: `EN 13306:2017`/).to_stderr_from_any_process
  end

  it "get amendment" do
    VCR.use_cassette "en_285_2015_a1_2021" do
      bib = Relaton::Cen::Bibliography.get "EN 285:2015+A1"
      expect(bib.docidentifier[0].content).to eq "EN 285:2015+A1:2021"
    end
  end

  it "get lates without part & year" do
    VCR.use_cassette "en_1325" do
      bib = Relaton::Cen::Bibliography.get "EN 1325"
      expect(bib.docidentifier[0].content).to eq "EN 1325"
    end
  end

  # `all parts` (relaton-cen#12): the family record, with every other part of
  # the family related to it.
  context "get all parts" do
    it "by reference" do
      VCR.use_cassette "en_1090_all_parts" do
        bib = Relaton::Cen::Bibliography.get "EN 1090 (all parts)"
        expect(bib.docidentifier[0].content).to eq "EN 1090"
        expect(bib.docidentifier[0].pubid.all_parts?).to be true
        parts = bib.relation.select { |r| r.type == "partOf" }.map { |r| r.bibitem.docidentifier[0].content }
        expect(parts).to include "EN 1090-2:2018", "EN 1090-5:2026"
        instance = bib.relation.detect { |r| r.type == "instanceOf" }
        expect(instance.bibitem.docidentifier[0].content).to eq "EN 1090-1:2009"
      end
    end

    it "by a reference that names one part", vcr: "en_1090_all_parts" do
      bib = Relaton::Cen::Bibliography.get "EN 1090-1 (all parts)"
      expect(bib.docidentifier[0].content).to eq "EN 1090"
    end

    it "by option, leaving the caller's options alone", vcr: "en_1090_all_parts" do
      opts = { all_parts: true }
      bib = Relaton::Cen::Bibliography.get "EN 1090", nil, opts
      expect(bib.docidentifier[0].content).to eq "EN 1090"
      expect(opts).to eq(all_parts: true)
    end

    it "by a parsed pubid (relaton#205)", vcr: "en_1090_all_parts" do
      pubid = Pubid::CenCenelec::Identifier.parse "EN 1090 (all parts)"
      hash = pubid.to_hash
      bib = Relaton::Cen::Bibliography.get pubid
      expect(bib.docidentifier[0].content).to eq "EN 1090"
      expect(pubid.to_hash).to eq hash
    end

    it "logs the reference it was asked for", vcr: "en_1090_all_parts" do
      expect do
        Relaton::Cen::Bibliography.get "EN 1090 (all parts)"
      end.to output(/\(EN 1090 \(all parts\)\) Found: `EN 1090`/).to_stderr_from_any_process
    end
  end

  context "get document by year" do
    it "in code" do
      VCR.use_cassette "cen_iso_ts_21003_7" do
        bib = Relaton::Cen::Bibliography.get "CEN ISO/TS 21003-7:2019"
        expect(bib.docidentifier[0].content).to eq "CEN ISO/TS 21003-7:2019"
      end
    end

    it "in option", vcr: "cen_iso_ts_21003_7" do
      expect do
        bib = Relaton::Cen::Bibliography.get "CEN ISO/TS 21003-7", "2019"
        expect(bib.docidentifier[0].content).to eq "CEN ISO/TS 21003-7:2019"
      end.to output(/\(CEN ISO\/TS 21003-7:2019\) Found: `CEN ISO\/TS 21003-7:2019`/).to_stderr_from_any_process
    end

    it "in option, with a parsed pubid (relaton#205)", vcr: "cen_iso_ts_21003_7" do
      pubid = Pubid::CenCenelec::Identifier.parse "CEN ISO/TS 21003-7"
      hash = pubid.to_hash
      expect do
        bib = Relaton::Cen::Bibliography.get pubid, "2019"
        expect(bib.docidentifier[0].content).to eq "CEN ISO/TS 21003-7:2019"
      end.to output(/\(CEN ISO\/TS 21003-7:2019\) Found: `CEN ISO\/TS 21003-7:2019`/).to_stderr_from_any_process
      expect(pubid.to_hash).to eq hash
    end

    it "return nil when year is incorrect" do
      VCR.use_cassette "cen_iso_ts_21003_7" do
        bib = ""
        expect do
          bib = Relaton::Cen::Bibliography.get "CEN ISO/TS 21003-7", "2018"
        end.to output(
          /\(CEN ISO\/TS 21003-7\) There was no match for `2018`/,
        ).to_stderr_from_any_process
        expect(bib).to be_nil
      end
    end
  end

  it "raise RequestError" do
    agent = double "HTTP agent"
    expect(agent).to receive(:user_agent_alias=)
    expect(agent).to receive(:get).and_raise Relaton::Core::HttpError.new("500")
    expect(Relaton::Core::HttpAgent).to receive(:new).and_return agent
    expect do
      Relaton::Cen::Bibliography.get "CEN ISO/TS 21003-7"
    end.to raise_error Relaton::RequestError
  end

  # An unrecognized query reference raises, so that relaton-cli can print
  # `"…" is not a recognized standards identifier`. Returning nil would make
  # "malformed" look like "not found". No request is made, so no cassette.
  it "raises when the reference is not an identifier" do
    expect { Relaton::Cen::Bibliography.get "CEN NOT FOUND" }
      .to raise_error Pubid::Errors::ParseError
  end

  it "returns nil when document doesn't exist" do
    VCR.use_cassette "en_99999999_not_found" do
      bib = ""
      expect do
        bib = Relaton::Cen::Bibliography.get "EN 99999999"
      end.to output(/\[relaton-cen\] INFO: \(EN 99999999\) Not found\./).to_stderr_from_any_process
      expect(bib).to be_nil
    end
  end

  it "returns nil when referense is empty" do
    bib = Relaton::Cen::Bibliography.get ""
    expect(bib).to be_nil
  end
end
