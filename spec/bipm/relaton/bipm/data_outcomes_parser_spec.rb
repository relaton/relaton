require "relaton/bipm/data_fetcher"

# Every path in this suite is relative to the suite root (spec/bipm): the
# rake harness runs it from there, but a standalone `rspec` from the repo
# root resolves them against the wrong CWD — the fixture reads ENOENT and
# `read_files` hands nils to `meeting_md`. Pin the CWD so both harnesses
# behave identically.
Dir.chdir(File.expand_path("../..", __dir__))

describe Relaton::Bipm::DataOutcomesParser do
  context "class methods" do
    it "::parse" do
      data_parser = double "data_parser"
      expect(data_parser).to receive(:parse)
      expect(described_class).to receive(:new).and_return data_parser
      described_class.parse :data_fetcher
    end
  end

  context "instance methods" do
    let(:index) { double "index" }
    let(:errors) { Hash.new(true) }
    let(:data_fetcher) { double "data_fetcher", output: "data", format: "yaml", ext: "yaml", files: [], index: index, errors: errors }
    subject { described_class.new data_fetcher }

    it "#parse" do
      expect(Dir).to receive(:[])
        .with("bipm-data-outcomes/{cctf,cgpm,cipm,ccauv,ccem,ccl,ccm,ccpr,ccqm,ccri,cct,ccu,jcrb}")
        .and_return ["bipm-data-outcomes/cgpm"]
      expect(subject).to receive(:fetch_body).with("bipm-data-outcomes/cgpm")
      subject.parse
    end

    it "#fetch_body" do
      expect(Dir).to receive(:[]).with("bipm-data-outcomes/cgpm/*-en").and_return ["cgpm/meetings-en"]
      expect(subject).to receive(:fetch_type).with("cgpm/meetings-en", "CGPM")
      subject.fetch_body "bipm-data-outcomes/cgpm"
    end

    it "#fetch_type" do
      expect(FileUtils).to receive(:mkdir_p).with("data/cgpm")
      expect(FileUtils).to receive(:mkdir_p).with("data/cgpm/meeting")
      expect(Dir).to receive(:[]).with("cgpm/meetings-en/*.{yml,yaml}").and_return ["cgpm/meetings-en/1.yml"]
      expect(subject).to receive(:fetch_meeting).with("cgpm/meetings-en/1.yml", "CGPM", "Meeting", "data/cgpm/meeting")
      subject.fetch_type("cgpm/meetings-en", "CGPM")
    end

    context "#contributors" do
      shared_examples "contributors" do |date, body, abbr, en, fr|
        it do
          contribs = subject.contributors date, body
          expect(contribs.size).to eq 2
          expect(contribs[0].role[0].type).to eq "publisher"
          expect(contribs[0].organization.abbreviation.content).to eq "BIPM"
          expect(contribs[0].organization.name[0].content).to eq "International Bureau of Weights and Measures"
          expect(contribs[0].organization.name[0].language).to eq "en"
          expect(contribs[0].organization.name[0].script).to eq "Latn"
          expect(contribs[0].organization.name[1].content).to eq "Bureau international des poids et mesures"
          expect(contribs[0].organization.uri[0].content).to eq "www.bipm.org"
          expect(contribs[1].role[0].type).to eq "author"
          expect(contribs[1].role[0].description[0].content).to eq "committee"
          expect(contribs[1].organization.name[0].content).to eq "BIPM"
          expect(contribs[1].organization.subdivision[0].type).to eq "committee"
          expect(contribs[1].organization.subdivision[0].abbreviation.content).to eq abbr
          expect(contribs[1].organization.subdivision[0].name[0].content).to eq en
          expect(contribs[1].organization.subdivision[0].name[1].content).to eq fr
        end
      end

      # The CCDS was renamed CCTF by the CIPM in 1997.
      it_should_behave_like "contributors", "1996-11-11", "CCTF", "CCDS",
                            "Consultative Committee for the Definition of the Second",
                            "Comité Consultatif pour la Définition de la Seconde"
      it_should_behave_like "contributors", "1997-11-11", "CCTF", "CCTF",
                            "Consultative Committee for Time and Frequency",
                            "Comité consultatif du temps et des fréquences"
      it_should_behave_like "contributors", "1998-11-11", "CCTF", "CCTF",
                            "Consultative Committee for Time and Frequency",
                            "Comité consultatif du temps et des fréquences"
      it_should_behave_like "contributors", "1999-11-11", "CCTF", "CCTF",
                            "Consultative Committee for Time and Frequency",
                            "Comité consultatif du temps et des fréquences"
    end

    context "#contributors of the other committees" do
      shared_examples "committee author" do |body, en, fr|
        it body do
          contribs = subject.contributors "2024-11-11", body
          expect(contribs.size).to eq 2
          expect(contribs[0].role[0].type).to eq "publisher"
          expect(contribs[1].role[0].type).to eq "author"
          expect(contribs[1].role[0].description[0].content).to eq "committee"
          expect(contribs[1].organization.name[0].content).to eq "BIPM"
          subdiv = contribs[1].organization.subdivision[0]
          expect(subdiv.type).to eq "committee"
          expect(subdiv.abbreviation.content).to eq body
          expect(subdiv.abbreviation.language).to eq "en"
          expect(subdiv.name.map(&:content)).to eq [en, fr]
          expect(subdiv.name.map(&:language)).to eq %w[en fr]
        end
      end

      it_should_behave_like "committee author", "CCAUV",
                            "Consultative Committee for Acoustics, Ultrasound and Vibration",
                            "Comité consultatif de l'acoustique, des ultrasons et des vibrations"
      it_should_behave_like "committee author", "CCEM",
                            "Consultative Committee for Electricity and Magnetism",
                            "Comité consultatif d'électricité et magnétisme"
      it_should_behave_like "committee author", "CCL", "Consultative Committee for Length",
                            "Comité consultatif des longueurs"
      it_should_behave_like "committee author", "CCM",
                            "Consultative Committee for Mass and Related Quantities",
                            "Comité consultatif pour la masse et les grandeurs apparentées"
      it_should_behave_like "committee author", "CCPR", "Consultative Committee for Photometry and Radiometry",
                            "Comité consultatif de photométrie et radiométrie"
      it_should_behave_like "committee author", "CCQM",
                            "Consultative Committee for Amount of Substance: Metrology in Chemistry and Biology",
                            "Comité consultatif pour la quantité de matière : métrologie en chimie et biologie"
      it_should_behave_like "committee author", "CCRI", "Consultative Committee for Ionizing Radiation",
                            "Comité consultatif des rayonnements ionisants"
      # "CCT" is the body of the thermometry committee; it is not the "CCTF".
      it_should_behave_like "committee author", "CCT", "Consultative Committee for Thermometry",
                            "Comité consultatif de thermométrie"
      it_should_behave_like "committee author", "CCU", "Consultative Committee for Units",
                            "Comité consultatif des unités"
      it_should_behave_like "committee author", "JCGM", "Joint Committee for Guides in Metrology",
                            "Comité commun pour les guides en métrologie"
      it_should_behave_like "committee author", "JCRB",
                            "Joint Committee of the Regional Metrology Organizations and the BIPM",
                            "Comité mixte des organisations régionales de métrologie et du BIPM"
    end

    context "#fetch_meeting" do
      it "no part" do
        expect(data_fetcher).to receive(:write_file) do |path, item|
          expect(path).to eq "data/cgpm/meeting/1.yaml"
          file = "fixtures/#{path}"
          File.write file, item.to_yaml, encoding: "UTF-8" unless File.exist? file
          saved_hash = YAML.load_file(file)
          item_hash = YAML.safe_load item.to_yaml
          expect(item_hash).to eq saved_hash
        end
        expect(subject).to receive(:fetch_resolution).with(
          body: "CGPM", en: kind_of(Hash), fr: kind_of(Hash),
          dir: "data/cgpm/meeting", src: kind_of(Array), num: "1"
        )
        expect(data_fetcher).to receive(:add_to_index).with("CGPM 1st Meeting (1889)", "data/cgpm/meeting/1.yaml")
        subject.fetch_meeting "fixtures/cgpm/meetings-en/meeting-01.yml", "CGPM", "Meeting", "data/cgpm/meeting"
      end

      it "with part" do
        allow(File).to receive(:read).and_wrap_original do |method, f, **args|
          file = f == "data/cipm/meeting/101.yaml" ? "fixtures/#{f.sub("101", "101_1")}" : f
          method.call file, **args
        end
        ["data/cipm/meeting/101-1.yaml", "data/cipm/meeting/101.yaml",
         "data/cipm/meeting/101.yaml", "data/cipm/meeting/101-2.yaml"].each do |expect_path|
          expect(data_fetcher).to receive(:write_file) do |path, item, **args|
            expect(path).to eq expect_path
            if item.relation.size == 1
              data_fetcher.files << path
              file = "fixtures/#{path.sub('101.', '101_1.')}"
            else
              expect(args[:warn_duplicate]).to be item.relation.empty? && nil
              file = "fixtures/#{path}"
            end
            item_yaml = item.to_yaml
            File.write file, item_yaml, encoding: "UTF-8" unless File.exist? file
            saved_hash = YAML.load_file(file)
            item_hash = YAML.safe_load item_yaml
            expect(item_hash).to eq saved_hash
          end
        end

        expect(subject).to receive(:fetch_resolution).with(
          body: "CIPM", en: kind_of(Hash), fr: kind_of(Hash),
          dir: "data/cipm/meeting", src: kind_of(Array), num: /\d+/
        ).twice

        expect(data_fetcher).to receive(:add_to_index).with("CIPM 101-1st Meeting (2012)", "data/cipm/meeting/101-1.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("CIPM 101-2st Meeting (2012)", "data/cipm/meeting/101-2.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("CIPM 101st Meeting (2012)", "data/cipm/meeting/101.yaml")
        subject.fetch_meeting "fixtures/cipm/meetings-en/meeting-101-1.yml", "CIPM", "Meeting", "data/cipm/meeting"
        subject.fetch_meeting "fixtures/cipm/meetings-en/meeting-101-2.yml", "CIPM", "Meeting", "data/cipm/meeting"
      end

      it "without fr" do
        outdir = "fixtures/data/jcrb/meeting"
        expect(data_fetcher).to receive(:write_file) do |path, item|
          item_yaml = item.to_yaml
          File.write path, item_yaml, encoding: "UTF-8" unless File.exist? path
          item_hash = YAML.safe_load item_yaml
          expect(item_hash).to eq(YAML.load_file(path))
        end.exactly(6).times

        expect(data_fetcher).to receive(:add_to_index).with("JCRB 48th Meeting (2024)", "#{outdir}/48.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("JCRB ACT 48-1 (2024)", "#{outdir}/action/2024-48-1.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("JCRB ACT 48-2 (2024)", "#{outdir}/action/2024-48-2.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("JCRB ACT 48-3 (2024)", "#{outdir}/action/2024-48-3.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("JCRB RES 48-1 (2024)", "#{outdir}/resolution/2024-48-1.yaml")
        expect(data_fetcher).to receive(:add_to_index).with("JCRB RES 48-2 (2024)", "#{outdir}/resolution/2024-48-2.yaml")

        subject.fetch_meeting "fixtures/jcrb/meetings-en/meeting-48.yml", "JCRB", "Meeting", outdir
      end
    end

    context "#parse_file" do
      let(:data_fetcher) { double "data_fetcher", output: "data", format: "xml", ext: "xml", files: [], index: index, errors: errors }
      it "xml" do
        expect(File).to receive(:read).with("file.xml", encoding: "UTF-8").and_return "xml"
        expect(Relaton::Bipm::Item).to receive(:from_xml).with("xml").and_return "item"
        expect(subject.parse_file("file.xml")).to eq "item"
      end
    end

    context "#fetch_resolution" do
      it "one resolution" do
        expect(FileUtils).to receive(:mkdir_p).with("data/cgpm/meeting/resolution")
        expect(data_fetcher).to receive(:write_file) do |path, item|
          expect(path).to eq "data/cgpm/meeting/resolution/1889-00.yaml"
          yaml = item.to_yaml
          file = "fixtures/#{path}"
          File.write file, yaml, encoding: "UTF-8" unless File.exist? file
          hash = YAML.safe_load(yaml)
          expect(hash).to eq YAML.load_file(file)
        end

        en = YAML.load_file "fixtures/cgpm/meetings-en/meeting-01.yml"
        fr = YAML.load_file "fixtures/cgpm/meetings-fr/meeting-01.yml"
        src = [Relaton::Bib::Uri.new(type: "src", content: "http://www.bipm.org/publications/cgpm/meeting-01.html")]

        expect(data_fetcher).to receive(:add_to_index).with("CGPM RES (1889)", "data/cgpm/meeting/resolution/1889-00.yaml")
        subject.fetch_resolution(
          body: "CGPM", en: en, fr: fr, dir: "data/cgpm/meeting", src: src, num: "1",
        )
      end

      it "multiple resolutions" do
        expect(FileUtils).to receive(:mkdir_p).with("data/cipm/meeting/decision").exactly(40).times
        expect(data_fetcher).to receive(:write_file) do |path, item|
          expect(path).to match(/data\/cipm\/meeting\/decision\/\d{4}-[\d-]{2,6}\.yaml/)
          yaml = item.to_yaml
          file = "fixtures/#{path}"
          File.write file, yaml, encoding: "UTF-8" unless File.exist? file
          hash = YAML.safe_load(yaml)
          expect(hash).to eq YAML.load_file(file)
        end.exactly(40).times

        en = YAML.load_file "fixtures/cipm/meetings-en/meeting-101-1.yml"
        fr = YAML.load_file "fixtures/cipm/meetings-fr/meeting-101-1.yml"
        src = [Relaton::Bib::Uri.new(type: "src", content: "http://www.bipm.org/publications/cipm/meeting-01.html")]

        expect(data_fetcher).to receive(:add_to_index).with(kind_of(String), kind_of(String)).exactly(40).times
        subject.fetch_resolution(
          body: "CIPM", en: en, fr: fr, dir: "data/cipm/meeting", src: src, num: "1",
        )
      end
    end

    context "#resolution_title" do
      it "don't create empty title" do
        en_res = { "title" => "" }
        fr_res = { "title" => "" }
        expect(subject.resolution_title(en_res, fr_res)).to eq []
      end
    end

    context "#resolution_fr_long_id" do
      shared_examples "resolution_fr_long_id" do |group, type, number, year, expected|
        it "special case" do
          fr_id = subject.resolution_fr_long_id group, type, number, year
          expect(fr_id).to eq expected
        end
      end

      it_behaves_like "resolution_fr_long_id", "CIPM", "Decision", "10-1", "2012", "Décision CIPM/10-1 (2012)"
      it_behaves_like "resolution_fr_long_id", "CIPM", "Resolution", "1", "2012", "Résolution 1 du CIPM (2012)"
      it_behaves_like "resolution_fr_long_id", "CGPM", "Resolution", "1", "2012", "Résolution 1 de la CGPM (2012)"
      it_behaves_like "resolution_fr_long_id", "CIPM", "NoTranslation", "", "2012", "NoTranslation du CIPM (2012)"
    end
  end
end
