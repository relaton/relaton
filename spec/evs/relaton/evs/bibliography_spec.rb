# frozen_string_literal: true

describe Relaton::Evs::Bibliography do
  # The designation-legend forms from evs.ee ("Standards designation"), over
  # the parse contract only — no network.
  describe ".parse" do
    it "parses a plain Estonian standard" do
      id = described_class.parse "EVS 945:2023"
      expect(id).to be_a Pubid::Evs::Identifiers::EstonianStandard
      expect(id.to_s).to eq "EVS 945:2023"
      expect(id.root.number).to eq "945"
      expect(id.root.year).to eq "2023"
    end

    it "parses the TS and TR faces" do
      expect(Pubid::Evs.parse("EVS-TS 1:2019").evs_type).to eq "TS"
      expect(Pubid::Evs.parse("EVS-TR 1:2019").evs_type).to eq "TR"
      expect(Pubid::Evs.parse("EVS 945:2023").root.number).to eq "945"
    end

    it "parses a national adoption of a European standard" do
      id = described_class.parse "EVS-EN 18216:2026"
      expect(id).to be_a Pubid::Evs::Identifiers::NationalAdoption
      expect(id.base.to_s).to eq "EN 18216:2026"
      expect(id.root.number).to eq "18216"
    end

    it "parses a national adoption through the EN ISO chain" do
      id = described_class.parse "EVS-EN ISO 9001:2015"
      expect(id.base.to_s).to eq "EN ISO 9001:2015"
      expect(id.base.adopted.to_s).to eq "ISO 9001:2015"
      expect(id.root.number).to eq "9001"
      expect(id.root.year).to eq "2015"
    end

    it "parses a national adoption of an amendment" do
      id = described_class.parse "EVS-EN ISO 9001:2015/A1:2024"
      expect(id.root.number).to eq "9001"
      expect(id.root.year).to eq "2015"
      expect(id.to_urn).to eq "urn:evs:en:iso:9001:2015:amd:1:2024"
    end

    it "parses the ISO/IEC joint adoption" do
      id = described_class.parse "EVS-EN ISO/IEC 27017:2026"
      expect(id.base.to_s).to eq "EN ISO/IEC 27017:2026"
      expect(id.to_urn).to eq "urn:evs:en:iso-iec:27017:2026"
    end

    it "parses direct international adoptions" do
      iso = described_class.parse "EVS-ISO 9001:2015"
      expect(iso).to be_a Pubid::Evs::Identifiers::InternationalAdoption
      expect(iso.intl_org).to eq "ISO"

      iec = described_class.parse "EVS-IEC 62368-1:2020"
      expect(iec.intl_org).to eq "IEC"
      expect(iec.part).to eq "1"
    end

    # The two citations that raised Pubid::Errors::ParseError before the EVS
    # designation set (pubid#822/#823): a supplement a direct adoption carries
    # itself, and the joint EVS-ISO/IEC designation.
    it "parses a supplement a direct international adoption carries itself" do
      consolidated = described_class.parse "EVS-ISO 28000:2022+A1:2024"
      expect(consolidated).to be_a Pubid::Evs::Identifiers::InternationalAdoption
      expect(consolidated.root.number).to eq "28000"
      expect(consolidated.root.year).to eq "2022"
      expect(consolidated.to_urn)
        .to eq "urn:evs:iso:28000:2022:plus:amd:1:2024"

      expect(described_class.parse("EVS-ISO 28000:2022/A1:2024").to_urn)
        .to eq "urn:evs:iso:28000:2022:amd:1:2024"
      expect(described_class.parse("EVS-ISO 28000:2022+AC:2024").to_urn)
        .to eq "urn:evs:iso:28000:2022:plus:cor:2024"
    end

    it "parses the joint EVS-ISO/IEC designation" do
      joint = described_class.parse "EVS-ISO/IEC 20000-1:2013"
      expect(joint).to be_a Pubid::Evs::Identifiers::InternationalAdoption
      expect(joint.intl_org).to eq "ISO/IEC"
      expect(joint.to_urn).to eq "urn:evs:iso-iec:20000-1:2013"
    end

    # The European adoption families: the adopted portion is the CEN/CENELEC
    # grammar's, so every one of its publishers is an EVS adoption too.
    it "parses the CEN, CLC and CEN/CLC adoptions" do
      expect(described_class.parse("EVS-CEN/TS 17267:2019").to_urn)
        .to eq "urn:evs:cen:17267:2019"
      expect(described_class.parse("EVS-CLC 50581:2012").to_urn)
        .to eq "urn:evs:clc:50581:2012"
      expect(described_class.parse("EVS-CEN/CLC 1:2019").to_urn)
        .to eq "urn:evs:cen-clc:1:2019"
      expect(described_class.parse("EVS-HD 60364-1:2008").to_urn)
        .to eq "urn:evs:hd:60364-1:2008"
    end

    it "parses the corrigendum spellings" do
      expect(described_class.parse("EVS-EN ISO 13485:2016/AC:2018").to_urn)
        .to eq "urn:evs:en:iso:13485:2016:cor:2018"
      expect(described_class.parse("EVS-EN 50581:2012+COR:2015").to_urn)
        .to eq "urn:evs:en:50581:2012:plus:cor:2015"
      expect(described_class.parse("EVS-EN 50581:2012/COR:2015").to_urn)
        .to eq "urn:evs:en:50581:2012:cor:2015"
    end

    it "parses the space prefix form to the same identifier" do
      space = described_class.parse "EVS EN 18216:2026"
      hyphen = described_class.parse "EVS-EN 18216:2026"
      expect(space.class).to eq hyphen.class
      expect(space.root.number).to eq hyphen.root.number
      # The printed separator is identity: each renders back as written.
      expect(space.to_s).to eq "EVS EN 18216:2026"
      expect(hyphen.to_s).to eq "EVS-EN 18216:2026"
    end

    it "parses supplements and national annexes" do
      expect(described_class.parse("EVS-EN 50581:2012+COR:2015").to_s)
        .to eq "EVS-EN 50581:2012+COR:2015"
      expect(described_class.parse("EVS-EN 1993-1-1:2005+NA:2010").to_s)
        .to eq "EVS-EN 1993-1-1:2005+NA:2010"
      expect(described_class.parse("EVS-EN 1993-1-1:2005/NA").to_s)
        .to eq "EVS-EN 1993-1-1:2005/NA"
    end

    it "parses draft designations" do
      expect(described_class.parse("prEVS-EN 18216:2026").to_s)
        .to eq "prEVS-EN 18216:2026"
    end

    it "parses language codes" do
      expect(described_class.parse("EVS 811:2018 et").language).to eq "et"
      expect(described_class.parse("EVS-EN 18216:2026 en").language).to eq "en"
      expect(described_class.parse("EVS 811:2018 et-en").language).to eq "et-en"
    end

    it "raises on a reference the grammar cannot read" do
      expect { described_class.parse "ISO 9001" }
        .to raise_error Pubid::Errors::ParseError
    end
  end

  describe ".get" do
    it "returns nil for an empty reference" do
      expect(described_class.get("")).to be_nil
      expect(described_class.get(nil)).to be_nil
    end

    context "with a national adoption", vcr: { cassette_name: "evs_en_18216_2026" } do
      it "fetches the record" do
        bib = described_class.get "EVS-EN 18216:2026"
        expect(bib).to be_a Relaton::Evs::ItemData
        expect(bib.docidentifier.first.content).to eq "EVS-EN 18216:2026"
        expect(bib.docidentifier.first.type).to eq "EVS"
        expect(bib.title.map(&:content).join(": ")).to include "Digital product passport"
        expect(bib.date.first.type).to eq "published"
        expect(bib.date.first.at.to_s).to eq "2026-06-15"
        expect(bib.relation.first.type).to eq "adoptedFrom"
        expect(bib.relation.first.bibitem.formattedref.content).to eq "EN 18216:2026"
        expect(bib.abstract.first.content).to include "data exchange protocols"
        expect(bib.ext.ics.first.code).to eq "35.240.63"
        expect(bib.ext.structuredidentifier.first.docnumber).to eq "18216"
        expect(bib.ext.structuredidentifier.first.agency).to eq ["EVS"]
        expect(bib.ext.flavor).to eq "evs"
        expect(bib.copyright.first.from).to eq "2026"
        expect(bib.place.first.city).to eq "Tallinn"
        expect(bib.fetched.to_s).to match(/\A\d{4}-\d{2}-\d{2}\z/)
      end
    end

    context "with a double adoption", vcr: { cassette_name: "evs_en_iso_14001_2026" } do
      it "splits the base documents into separate adoptedFrom relations" do
        bib = described_class.get "EVS-EN ISO 14001:2026"
        expect(bib.relation.map { |r| r.bibitem.formattedref.content })
          .to eq ["ISO 14001:2026", "EN ISO 14001:2026"]
      end
    end

    context "with a language code", vcr: { cassette_name: "evs_en_18216_2026_et" } do
      it "fetches the Estonian-language product" do
        bib = described_class.get "EVS-EN 18216:2026 et"
        expect(bib.language).to eq ["et"]
        # The Estonian page carries the same date badge and "Base Documents"
        # group under Estonian labels.
        expect(bib.date.first.at.to_s).to eq "2026-06-15"
        expect(bib.relation.first.type).to eq "adoptedFrom"
        expect(bib.relation.first.bibitem.formattedref.content).to eq "EN 18216:2026"
      end
    end

    # The bilingual code is served by the English locale, so the record is the
    # English product; only the language code itself differs in the URL.
    context "with the bilingual code", vcr: { cassette_name: "evs_en_18216_2026_et_en" } do
      it "fetches the English-language product" do
        bib = described_class.get "EVS-EN 18216:2026 et-en"
        expect(bib.language).to eq ["en"]
        expect(bib.docidentifier.first.content).to eq "EVS-EN 18216:2026"
        expect(bib.relation.first.bibitem.formattedref.content).to eq "EN 18216:2026"
      end
    end

    # The consolidated document ("main + amendment") is the issue's headline
    # citation: it raised Pubid::Errors::ParseError before pubid#823, and the
    # catalogue files it under its own `-consolidated` product page, apart from
    # the amendment it consolidates.
    context "with a consolidated direct adoption",
            vcr: { cassette_name: "evs_iso_28000_2022_a1_2024_consolidated" } do
      it "fetches the consolidated record, with its base and its amendment" do
        bib = described_class.get "EVS-ISO 28000:2022+A1:2024"
        expect(bib.docidentifier.first.content).to eq "EVS-ISO 28000:2022+A1:2024"
        expect(bib.date.first.at.to_s).to eq "2024-10-15"
        expect(bib.relation.map { |r| r.bibitem.formattedref.content })
          .to eq ["ISO 28000:2022/Amd 1:2024", "ISO 28000:2022"]
        expect(bib.title.map(&:content).join(": "))
          .to include "ISO 28000:2022/Amd 1:2024"
      end
    end

    context "with the amendment alone",
            vcr: { cassette_name: "evs_iso_28000_2022_a1_2024" } do
      it "fetches the supplement-only record, not the consolidated one" do
        bib = described_class.get "EVS-ISO 28000:2022/A1:2024"
        expect(bib.docidentifier.first.content).to eq "EVS-ISO 28000:2022/A1:2024"
        expect(bib.relation.map { |r| r.bibitem.formattedref.content })
          .to eq ["ISO 28000:2022/Amd 1:2024"]
      end
    end

    # An EN adoption of a consolidated bundle keeps its supplement behind the
    # `base` chain, so the consolidated page is reached through the nested
    # `consolidates` edge rather than an EVS-level separator.
    context "with a consolidated national adoption",
            vcr: { cassette_name: "evs_en_iso_iec_27001_2023_a1_2024_consolidated" } do
      it "fetches the consolidated record" do
        bib = described_class.get "EVS-EN ISO/IEC 27001:2023+A1:2024"
        expect(bib.docidentifier.first.content)
          .to eq "EVS-EN ISO/IEC 27001:2023+A1:2024"
        expect(bib.relation.map { |r| r.bibitem.formattedref.content }).to eq [
          "ISO/IEC 27001:2022", "EN ISO/IEC 27001:2023",
          "ISO/IEC 27001:2022/Amd 1:2024", "EN ISO/IEC 27001:2023/A1:2024",
        ]
      end
    end

    context "with the joint EVS-ISO/IEC designation",
            vcr: { cassette_name: "evs_iso_iec_20000_1_2013" } do
      it "fetches the record" do
        bib = described_class.get "EVS-ISO/IEC 20000-1:2013"
        expect(bib.docidentifier.first.content).to eq "EVS-ISO/IEC 20000-1:2013"
        expect(bib.relation.first.bibitem.formattedref.content)
          .to eq "ISO/IEC 20000-1:2011"
      end
    end

    context "with a corrigendum",
            vcr: { cassette_name: "evs_en_iso_13485_2016_ac_2018" } do
      it "fetches the record" do
        bib = described_class.get "EVS-EN ISO 13485:2016/AC:2018"
        expect(bib.docidentifier.first.content).to eq "EVS-EN ISO 13485:2016/AC:2018"
        expect(bib.date.first.at.to_s).to eq "2018-05-03"
        expect(bib.relation.first.bibitem.formattedref.content)
          .to eq "EN ISO 13485:2016/AC:2018"
      end
    end

    context "with a plain Estonian standard", vcr: { cassette_name: "evs_945_2023" } do
      it "fetches the record, which adopts nothing" do
        bib = described_class.get "EVS 945:2023"
        expect(bib.docidentifier.first.content).to eq "EVS 945:2023"
        expect(bib.date.first.at.to_s).to eq "2023-07-03"
        expect(bib.relation).to eq []
        expect(bib.ext.doctype.content).to eq "standard"
      end
    end

    # The shop prints the TS face as `EVS/TS`, the grammar reads `EVS-TS`
    # (relaton#655 residual): the docidentifier is the catalogue's own
    # designation, so the two spellings meet on one record.
    context "with the TS face", vcr: { cassette_name: "evs_ts_1_2025" } do
      it "fetches the record and types its doctype" do
        bib = described_class.get "EVS-TS 1:2025"
        expect(bib.docidentifier.first.content).to eq "EVS/TS 1:2025"
        expect(bib.ext.doctype.content).to eq "technical-specification"
      end
    end

    context "with a direct IEC adoption", vcr: { cassette_name: "evs_iec_60050_826_2006" } do
      it "fetches the record" do
        bib = described_class.get "EVS-IEC 60050-826:2006"
        expect(bib.docidentifier.first.content).to eq "EVS-IEC 60050-826:2006"
        expect(bib.relation.first.bibitem.formattedref.content)
          .to eq "IEC 60050-826:2004"
      end
    end

    # A citation the grammar reads but the shop does not list is a catalogue
    # gap, not a processor defect: it answers nil (no ParseError, no hit).
    context "with a designation the catalogue does not list",
            vcr: { cassette_name: "evs_cen_ts_17267_2019_not_found" } do
      it "returns nil" do
        expect(described_class.get("EVS-CEN/TS 17267:2019")).to be_nil
      end
    end

    context "with an unknown document", vcr: { cassette_name: "not_found" } do
      it "returns nil" do
        expect(described_class.get("EVS-EN 99999:2099")).to be_nil
      end
    end
  end

  describe ".search" do
    it "raises Relaton::RequestError on a transport failure" do
      stub_request(:any, %r{evs\.ee}).to_timeout
      expect { described_class.search("EVS-EN 18216:2026") }
        .to raise_error Relaton::RequestError
    end
  end
end
