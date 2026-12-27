RSpec.describe Relaton::Db::Registry do
  before { Relaton::Db.reset_configuration! }

  it "outputs backend not present" do
    stub_const "Relaton::Db::Registry::SUPPORTED_GEMS", ["not_supported_gem"]
    expect { Relaton::Db::Registry.clone.instance }.to output(
      /\[relaton-db\] ERROR: backend not_supported_gem not present/,
    ).to_stderr_from_any_process
  end

  it "finds ISO processor" do
    expect(Relaton::Db::Registry.instance.find_processor("relaton_iso"))
      .to be_instance_of Relaton::Iso::Processor
  end

  # A flavor with a processor that is not in SUPPORTED_GEMS is never
  # registered, so Db#fetch cannot route to it. IALA shipped like that.
  it "lists every flavor processor in SUPPORTED_GEMS" do
    lib = File.expand_path("../../lib", __dir__)
    flavors = Dir[File.join(lib, "relaton/*/processor.rb")].map do |file|
      File.dirname(file).delete_prefix("#{lib}/")
    end
    # relaton/core holds the abstract base processor, not a flavor.
    expect(Relaton::Db::Registry::SUPPORTED_GEMS)
      .to match_array(flavors - ["relaton/core"])
  end

  it "returns supported processors" do
    processors = Relaton::Db::Registry.instance.supported_processors
    expect(processors).to include :relaton_iso
  end

  context "finds processor by type" do
    it "CN" do
      expect(Relaton::Db::Registry.instance.by_type("CN")).to be_instance_of Relaton::Gb::Processor
    end

    it "IEC" do
      expect(Relaton::Db::Registry.instance.by_type("IEC")).to be_instance_of Relaton::Iec::Processor
    end

    it "IETF" do
      expect(Relaton::Db::Registry.instance.by_type("IETF")).to be_instance_of Relaton::Ietf::Processor
    end

    it "ISO" do
      expect(Relaton::Db::Registry.instance.by_type("ISO")).to be_instance_of Relaton::Iso::Processor
    end

    it "ITU" do
      expect(Relaton::Db::Registry.instance.by_type("ITU")).to be_instance_of Relaton::Itu::Processor
    end

    it "NIST" do
      expect(Relaton::Db::Registry.instance.by_type("NIST")).to be_instance_of Relaton::Nist::Processor
    end

    it "OGC" do
      expect(Relaton::Db::Registry.instance.by_type("OGC")).to be_instance_of Relaton::Ogc::Processor
    end

    it "CC" do
      expect(Relaton::Db::Registry.instance.by_type("CC")).to be_instance_of Relaton::Calconnect::Processor
    end

    it "OMG" do
      expect(Relaton::Db::Registry.instance.by_type("OMG")).to be_instance_of Relaton::Omg::Processor
    end

    it "UN" do
      expect(Relaton::Db::Registry.instance.by_type("UN")).to be_instance_of Relaton::Un::Processor
    end

    it "W3C" do
      expect(Relaton::Db::Registry.instance.by_type("W3C")).to be_instance_of Relaton::W3c::Processor
    end

    it "IEEE" do
      expect(Relaton::Db::Registry.instance.by_type("IEEE")).to be_instance_of Relaton::Ieee::Processor
    end

    it "IHO" do
      expect(Relaton::Db::Registry.instance.by_type("IHO")).to be_instance_of Relaton::Iho::Processor
    end

    it "BIPM" do
      expect(Relaton::Db::Registry.instance.by_type("BIPM")).to be_instance_of Relaton::Bipm::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("CCTF"))
        .to be_instance_of Relaton::Bipm::Processor
    end

    it "ECMA" do
      expect(Relaton::Db::Registry.instance.by_type("ECMA")).to be_instance_of Relaton::Ecma::Processor
    end

    it "CIE" do
      expect(Relaton::Db::Registry.instance.by_type("CIE")).to be_instance_of Relaton::Cie::Processor
    end

    it "BSI" do
      expect(Relaton::Db::Registry.instance.by_type("BSI")).to be_instance_of Relaton::Bsi::Processor
    end

    it "CEN" do
      expect(Relaton::Db::Registry.instance.by_type("CEN")).to be_instance_of Relaton::Cen::Processor
    end

    it "IANA" do
      expect(Relaton::Db::Registry.instance.by_type("IANA")).to be_instance_of Relaton::Iana::Processor
    end

    it "3GPP" do
      expect(Relaton::Db::Registry.instance.by_type("3GPP")).to be_instance_of Relaton::ThreeGpp::Processor
    end

    it "OASIS" do
      expect(Relaton::Db::Registry.instance.by_type("OASIS")).to be_instance_of Relaton::Oasis::Processor
    end

    it "DOI" do
      expect(Relaton::Db::Registry.instance.by_type("DOI")).to be_instance_of Relaton::Doi::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("doi:10.1000/182"))
        .to be_instance_of Relaton::Doi::Processor
    end

    it "JIS" do
      expect(Relaton::Db::Registry.instance.by_type("JIS")).to be_instance_of Relaton::Jis::Processor
    end

    it "XSF" do
      expect(Relaton::Db::Registry.instance.by_type("XEP")).to be_instance_of Relaton::Xsf::Processor
    end

    it "BSH" do
      expect(Relaton::Db::Registry.instance.by_type("BSH")).to be_instance_of Relaton::Bsh::Processor
    end

    it "CCSDS" do
      expect(Relaton::Db::Registry.instance.by_type("CCSDS")).to be_instance_of Relaton::Ccsds::Processor
    end

    it "ETSI" do
      expect(Relaton::Db::Registry.instance.by_type("ETSI")).to be_instance_of Relaton::Etsi::Processor
    end

    it "ISBN" do
      expect(Relaton::Db::Registry.instance.by_type("ISBN")).to be_instance_of Relaton::Isbn::Processor
    end

    # A mixed-case prefix (`arXiv`, `Adobe`) matches in any case: the CLI
    # upcases `--type`.
    it "arXiv, in any case" do
      %w[arXiv ARXIV arxiv].each do |type|
        expect(Relaton::Db::Registry.instance.by_type(type)).to be_instance_of Relaton::Arxiv::Processor
      end
    end

    it "Adobe, in any case" do
      expect(Relaton::Db::Registry.instance.by_type("ADOBE")).to be_instance_of Relaton::Adobe::Processor
    end

    it "JCGM" do
      expect(Relaton::Db::Registry.instance.by_type("JCGM")).to be_instance_of Relaton::Jcgm::Processor
    end

    it "IALA" do
      expect(Relaton::Db::Registry.instance.by_type("IALA")).to be_instance_of Relaton::Iala::Processor
    end

    it "SAE" do
      expect(Relaton::Db::Registry.instance.by_type("SAE")).to be_instance_of Relaton::Sae::Processor
    end

    it "NISO" do
      expect(Relaton::Db::Registry.instance.by_type("NISO")).to be_instance_of Relaton::Niso::Processor
    end

    it "NEMA" do
      expect(Relaton::Db::Registry.instance.by_type("NEMA")).to be_instance_of Relaton::Nema::Processor
    end

    it "ASTM" do
      expect(Relaton::Db::Registry.instance.by_type("ASTM"))
        .to be_instance_of Relaton::Astm::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("ASTM F0136-11"))
        .to be_instance_of Relaton::Astm::Processor
    end

    it "AAMI" do
      expect(Relaton::Db::Registry.instance.by_type("AAMI"))
        .to be_instance_of Relaton::Aami::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("AAMI TIR97:2019"))
        .to be_instance_of Relaton::Aami::Processor
    end

    it "API" do
      expect(Relaton::Db::Registry.instance.by_type("API"))
        .to be_instance_of Relaton::Api::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("API SPEC 5L"))
        .to be_instance_of Relaton::Api::Processor
    end

    it "ASME" do
      expect(Relaton::Db::Registry.instance.by_type("ASME"))
        .to be_instance_of Relaton::Asme::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("ASME B73.1-2026"))
        .to be_instance_of Relaton::Asme::Processor
    end

    it "ASD-STAN" do
      expect(Relaton::Db::Registry.instance.by_type("ASD-STAN"))
        .to be_instance_of Relaton::AsdStan::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("ASD-STAN EN 9100:2018"))
        .to be_instance_of Relaton::AsdStan::Processor
    end

    it "AIA" do
      expect(Relaton::Db::Registry.instance.by_type("AIA"))
        .to be_instance_of Relaton::Aia::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("AIA/NAS 979"))
        .to be_instance_of Relaton::Aia::Processor
    end

    it "AMCA" do
      expect(Relaton::Db::Registry.instance.by_type("AMCA"))
        .to be_instance_of Relaton::Amca::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("AMCA Standard 803-26"))
        .to be_instance_of Relaton::Amca::Processor
    end

    it "ASHRAE" do
      expect(Relaton::Db::Registry.instance.by_type("ASHRAE"))
        .to be_instance_of Relaton::Ashrae::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("ASHRAE 62.1-2022"))
        .to be_instance_of Relaton::Ashrae::Processor
    end

    it "CSA" do
      expect(Relaton::Db::Registry.instance.by_type("CSA"))
        .to be_instance_of Relaton::Csa::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("CSA A123.1:19"))
        .to be_instance_of Relaton::Csa::Processor
    end

    it "EVS" do
      expect(Relaton::Db::Registry.instance.by_type("EVS")).to be_instance_of Relaton::Evs::Processor
      expect(Relaton::Db::Registry.instance.processor_by_ref("EVS-EN 18216:2026"))
        .to be_instance_of Relaton::Evs::Processor
    end

    context "PLATEAU" do
      let(:processor) { Relaton::Db::Registry.instance.by_type("PLATEAU") }
      before { processor }

      it "finds processor" do
        expect(processor).to be_instance_of Relaton::Plateau::Processor
      end

      it "fetch data" do
        require "relaton/plateau/data_fetcher"
        expect(Relaton::Plateau::DataFetcher).to receive(:fetch)
          .with("plateau-handbooks", output: "dir", format: "xml")
        processor.fetch_data "plateau-handbooks", output: "dir", format: "xml"
      end

      it "from_xml" do
        require "relaton/plateau"
        expect(Relaton::Plateau::Item).to receive(:from_xml)
          .with(:xml).and_return :bibitem
        expect(processor.from_xml(:xml)).to eq :bibitem
      end

      it "grammar_hash" do
        expect(processor.grammar_hash).to be_instance_of String
      end

      it "remove_index_file" do
        index = double "index"
        expect(index).to receive(:remove_file)
        expect(Relaton::Index).to receive(:find_or_create).and_return index
        processor.remove_index_file
      end
    end
  end

  context "processors_by_prefix" do
    let(:registry) { Relaton::Db::Registry.instance }

    it "finds a single processor by exact prefix" do
      expect(registry.processors_by_prefix("NIST").map(&:short)).to eq [:relaton_nist]
    end

    it "finds the JCGM processor by its prefix (no longer BIPM's)" do
      expect(registry.processors_by_prefix("JCGM").map(&:short)).to eq [:relaton_jcgm]
    end

    it "finds a processor by a secondary prefix of the same flavor" do
      expect(registry.processors_by_prefix("NBS").map(&:short)).to eq [:relaton_nist]
    end

    it "finds all processors owning a conflicting prefix, in registration order" do
      expect(registry.processors_by_prefix("ISO/IEC").map(&:short))
        .to eq [:relaton_iec, :relaton_iso]
    end

    it "matches case-insensitively" do
      expect(registry.processors_by_prefix("iso/iec").map(&:short))
        .to eq registry.processors_by_prefix("ISO/IEC").map(&:short)
    end

    it "returns [] for an unknown prefix" do
      expect(registry.processors_by_prefix("BOGUS")).to eq []
    end

    it "routes a pubid-sourced non-obvious prefix (BSI DD)" do
      expect(registry.processors_by_prefix("DD").map(&:short)).to eq [:relaton_bsi]
    end
  end

  it "sources a flavor's #prefixes from pubid (BSI includes DD)" do
    expect(Relaton::Db::Registry.instance.find_processor(:relaton_bsi).prefixes)
      .to include("DD", "BS", "PD")
  end

  it "defaults #prefixes to [prefix] for a flavor with no pubid backing" do
    expect(Relaton::Db::Registry.instance.find_processor(:relaton_un).prefixes)
      .to eq ["UN"]
  end

  # OMG reads its prefixes from Pubid::Omg, which has only its own token.
  it "sources OMG's #prefixes from pubid" do
    processor = Relaton::Db::Registry.instance.find_processor(:relaton_omg)
    expect(processor.instance_variable_get(:@pubid_flavor)).to eq :Omg
    expect(processor.prefixes).to eq ["OMG"]
  end

  it "find processot by dataset" do
    expect(Relaton::Db::Registry.instance.find_processor_by_dataset("nist-tech-pubs"))
      .to be_instance_of Relaton::Nist::Processor
  end

  it "find processor by dataset" do
    expect(Relaton::Db::Registry.instance.find_processor_by_dataset("etsi-csv"))
      .to be_instance_of Relaton::Etsi::Processor
  end

  context "#class_by_publisher (relaton#205)" do
    let(:registry) { Relaton::Db::Registry.instance }

    it "names the flavor whose own prefix is the publisher" do
      expect(registry.class_by_publisher("ISO")).to eq :relaton_iso
      expect(registry.class_by_publisher("IEC")).to eq :relaton_iec
      expect(registry.class_by_publisher("IEEE")).to eq :relaton_ieee
      expect(registry.class_by_publisher("ASTM")).to eq :relaton_astm
    end

    it "is nil for a publisher no flavor serves" do
      expect(registry.class_by_publisher("OECD")).to be_nil
    end
  end

  context "#route (relaton#205)" do
    let(:registry) { described_class.instance }

    # One canonical reference per flavor: the form the flavor's data writes.
    {
      "GB/T 20223-2006" => :relaton_gb,
      "IEC 60050-102:2007" => :relaton_iec,
      "RFC 3986" => :relaton_ietf,
      "ISO 19115-1:2014" => :relaton_iso,
      "ITU-T G.993.5" => :relaton_itu,
      "NIST SP 800-38A" => :relaton_nist,
      "OGC 19-025r1" => :relaton_ogc,
      "CC/DIR 10005" => :relaton_calconnect,
      "OMG AMI4CCM 1.0" => :relaton_omg,
      "UN TRADE/CEFACT/2004/32" => :relaton_un,
      "W3C xml-names" => :relaton_w3c,
      "IEEE 802.11-2016" => :relaton_ieee,
      "IHO S-4" => :relaton_iho,
      "CGPM Resolution (1889)" => :relaton_bipm,
      "Metrologia 29 6 373" => :relaton_bipm,
      "ECMA-6" => :relaton_ecma,
      "CIE 001-1980" => :relaton_cie,
      "BS 8888:2020" => :relaton_bsi,
      "CEN/TS 17267" => :relaton_cen,
      "IANA auto-response-parameters" => :relaton_iana,
      "3GPP TS 23.040" => :relaton_3gpp,
      "OASIS amqp-core" => :relaton_oasis,
      "doi:10.6028/NIST.IR.8245" => :relaton_doi,
      "JIS X 0208" => :relaton_jis,
      # WES (Japan Welding Engineering Society) is in the JIS flavor
      # (relaton-jis#18).
      "WES 7700-1:2019" => :relaton_jis,
      # pubid does not parse this form yet: the JIS prefix regex routes it.
      "WES TR 2032:2024" => :relaton_jis,
      "XEP 0001" => :relaton_xsf,
      "BSH 20061" => :relaton_bsh,
      "CCSDS 230.2-G-1" => :relaton_ccsds,
      "ETSI EN 300 175-1" => :relaton_etsi,
      "ISBN 978-0-306-40615-7" => :relaton_isbn,
      "PLATEAU Handbook #00 1.0" => :relaton_plateau,
      "OIML R 138" => :relaton_oiml,
      "JCGM 100:2008" => :relaton_jcgm,
      "ПМГ 03-2025" => :relaton_easc,
      "GOST R 34.12-2015" => :relaton_gost,
      "Adobe TN 5014" => :relaton_adobe,
      "IALA S1070" => :relaton_iala,
      "SAE J3016" => :relaton_sae,
      # SAE's native edition code: Pubid::Sae reads the month.
      "SAE J3016_202104" => :relaton_sae,
      # EU legal acts (relaton#44): Pubid::Eu reads the canonical form.
      "EU Regulation 1227/2011" => :relaton_eu,
      "EU Directive 2016/680" => :relaton_eu,
      # arXiv (relaton#42): Pubid::Arxiv's exact parse, and the prefix
      # regex for a lower-case prefix, which Pubid.parse does not route.
      "arXiv:2301.00001" => :relaton_arxiv,
      "arXiv:hep-th/9901001v2" => :relaton_arxiv,
      "arxiv:2301.00001v1" => :relaton_arxiv,
      # EVS (relaton#655): Pubid::Evs reads the national-adoption form.
      "EVS-EN 18216:2026" => :relaton_evs,
      # ANSI (relaton#45): Pubid::Ansi's exact parse leads, with or
      # without a co-publisher; the flavour holds no catalogue.
      "ANSI X9.62-2005" => :relaton_ansi,
      "ANSI/IEEE 528" => :relaton_ansi,
      "ANSI/UL 94-2023" => :relaton_ansi,
      # NISO: its own flavor, independent of ANSI. The joint ANSI/NISO
      # designation keeps its ANSI parse and routes to ANSI, whose
      # co-publisher fall-through asks NISO.
      "NISO RP-30-2020" => :relaton_niso,
      "NISO RP-2005-02" => :relaton_niso,
      "NISO TR-06-2017" => :relaton_niso,
      "ANSI/NISO Z39.88-2004 (R2010)" => :relaton_ansi,
      # NEMA: its own flavor. Bare designations and the store's space form
      # route to NEMA; the joint ANSI/NEMA designation keeps its
      # Pubid::Nema parse and routes to ANSI as its printed lead, whose
      # co-publisher fall-through asks NEMA; the co-published
      # ANSI/ASHRAE/NEMA form is claimed by NEMA's default prefix.
      "NEMA MG 10070-2026" => :relaton_nema,
      "ANSI NEMA MW 01000-2025" => :relaton_nema,
      "ANSI/ASHRAE/NEMA Standard 201-2016 (RA2020)" => :relaton_nema,
      "ANSI/NEMA C78.377-2017 (R2024)" => :relaton_ansi,
      # No exact parse (the `Std` keyword): IEEE keeps the reference, as
      # before the ANSI flavour, for its substring scan.
      "ANSI/IEEE Std C63.4-2014" => :relaton_ieee,
      # ASD-STAN (relaton#951): its programmes print their own tokens, which
      # `Pubid::AsdStan` reads exactly — the Safety Management System standard
      # with its issue after a space the printed form joins with a hyphen.
      "S1000D" => :relaton_asd_stan,
      "ASD-STE100" => :relaton_asd_stan,
      "ASD-STAN prEN 9100:2018" => :relaton_asd_stan,
      "SM-0001 Issue C" => :relaton_asd_stan,
      # AIA (relaton#951): the NAS/NASM mailings' series tokens route to the
      # flavour through `Pubid::Aia`, not through pubid's generic router (which
      # read a bare `NAS 1149` as GB).
      "NAS 1149 Rev 3" => :relaton_aia,
      "MS 24665" => :relaton_aia,
      "AIA/NAS 979" => :relaton_aia,
      # AMCA (relaton#951): the `AMCA` token and the joint `ANSI/AMCA` form.
      # The joint form keeps its ANSI lead, whose co-publisher fall-through
      # asks AMCA.
      "AMCA Standard 803-26" => :relaton_amca,
      "AMCA 99-16" => :relaton_amca,
      "ANSI/AMCA Standard 208-18" => :relaton_ansi,
      # ASHRAE (relaton#951): a bare `ASHRAE 62.1-2022` routes by its prefix;
      # the joint `ANSI/ASHRAE` form keeps its ANSI lead.
      "ASHRAE 62.1-2022" => :relaton_ashrae,
      "ASHRAE Guideline 36-2018" => :relaton_ashrae,
      "ANSI/ASHRAE Standard 62.1-2022" => :relaton_ansi,
      # CSA (relaton#951): the `CSA` token and the `CAN/CSA` adopted form. A
      # joint `ASME …/CSA B45.2` designation is ASME's and keeps its ASME lead.
      "CSA A123.1:19" => :relaton_csa,
      "CAN/CSA-Z662" => :relaton_csa,
      "ASME A112.19.1/CSA B45.2-2024" => :relaton_asme,
      "draft-abarth-cake-01" => :relaton_ietf,
    }.each do |ref, short|
      it "routes #{ref.inspect} to #{short}" do
        expect(registry.route(ref).first).to be short
      end
    end

    it "hands over the parsed pubid of an exact parse" do
      stdclass, pubid = registry.route "ISO 19115-1:2014"
      expect(stdclass).to be :relaton_iso
      expect(pubid).to be_a Pubid::Iso::Identifier
      expect(pubid.to_s).to eq "ISO 19115-1:2014"
    end

    context "a co-published identifier: the printed form decides" do
      {
        "ISO/IEC 27001:2022" => :relaton_iso,
        "ISO/IEC/IEEE 8802-3:2021" => :relaton_iso,
        "IEC/ISO 27001:2022" => :relaton_iec,
      }.each do |ref, short|
        it "routes #{ref.inspect} to #{short}" do
          expect(registry.route(ref).first).to be short
        end
      end

      it "drops a parse by another co-publisher's flavor" do
        expect(registry.route("ISO/IEC 27001:2022").last).to be_nil
      end
    end

    context "a partial parse by another flavor does not route" do
      {
        "ATN5014" => :relaton_adobe,
        "CCTF" => :relaton_bipm,
        "ISO REF" => :relaton_iso,
        "DD 240" => :relaton_bsi,
      }.each do |ref, short|
        it "routes #{ref.inspect} to #{short}" do
          expect(registry.route(ref).first).to be short
        end
      end
    end

    [
      "978-0-306-40615-7", # a bare ISBN: IEC reads it as `IEC 978-...`
      "10.6028/NIST.IR.8245", # a bare DOI: Pubid::Un parses it exactly
      "TRADE/CEFACT/2004/32", # a UN symbol without the UN token
      "ABC 123456",
    ].each do |ref|
      it "raises for #{ref.inspect}, which no flavor recognizes" do
        expect { registry.route(ref) }
          .to raise_error Relaton::UnknownReferenceError, /#{Regexp.escape ref}/
      end
    end

    context "a flavor whose identifiers print no publisher token" do
      {
        "19-025r1" => :relaton_ogc,
        "TS 23.207:REL-18/18.0.0" => :relaton_3gpp,
        "TR 00.01U:UMTS/3.0.0" => :relaton_3gpp,
      }.each do |ref, short|
        it "routes the bare #{ref.inspect} to #{short}" do
          expect(registry.route(ref).first).to be short
        end
      end
    end

    it "raises for a URN no flavor owns, not ArgumentError" do
      expect { registry.route("urn:foo:bar") }
        .to raise_error Relaton::UnknownReferenceError
    end

    it "keeps the prefix fallback for a combined reference" do
      expect(registry.route("ISO 19115-1, Amd 1")).to eq [:relaton_iso, nil]
    end

    it "does not depend on the registration order" do
      refs = ["ISO/IEC 27001:2022", "IEC 60050-102:2007", "ATN5014",
              "doi:10.6028/NIST.IR.8245", "BS 8888:2020", "OGC 19-025r1"]
      expected = refs.map { |ref| registry.route(ref).first }
      original = registry.processors
      registry.instance_variable_set :@processors, original.to_a.reverse.to_h
      expect(refs.map { |ref| registry.route(ref).first }).to eq expected
    ensure
      registry.instance_variable_set :@processors, original
    end
  end
end
