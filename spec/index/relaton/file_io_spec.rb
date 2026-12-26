require "uri"

describe Relaton::Index::FileIO do
  it "create FileIO" do
    fio = described_class.new("iso", url: :url, filename: :filename)
    expect(fio.instance_variable_get(:@dir)).to eq "iso"
    expect(fio.instance_variable_get(:@url)).to eq :url
    expect(fio.instance_variable_get(:@filename)).to eq :filename
  end

  context "instace methods" do
    subject do
      subj = Relaton::Index::FileIO.new("iso", filename: "index.yaml", pubid_class: pubid_class)
      subj.instance_variable_set(:@file, "index.yaml")
      subj
    end
    let(:pubid_class) { TestIdentifier }

    context "#deserialize_pubid" do
      let(:file_io) { described_class.new("iso", filename: "index.yaml", pubid_class: pubid_class) }
      let(:index) { [{ id: { publisher: "ISO", number: 1 } }] }

      context "when pubid_class is specified" do
        subject { file_io.deserialize_pubid(index) }

        it "deserializes pubid objects" do
          expect(subject.first[:id]).to eq(TestIdentifier.create(publisher: "ISO", number: 1))
        end

        it "sets sorted to true when index is sorted by number" do
          sorted_index = [
            { id: { publisher: "ISO", number: 1 }, file: "f1" },
            { id: { publisher: "ISO", number: 2 }, file: "f2" },
          ]
          expect(Relaton.logger_pool).not_to receive(:warn)
          file_io.deserialize_pubid(sorted_index)
          expect(file_io.sorted).to be true
        end

        it "sorts an unsorted index, warns, and sets sorted to true" do
          unsorted_index = [
            { id: { publisher: "ISO", number: 2 }, file: "f2" },
            { id: { publisher: "ISO", number: 1 }, file: "f1" },
          ]
          expect(Relaton.logger_pool)
            .to receive(:warn).with(/is not sorted by id number/, anything)
          result = file_io.deserialize_pubid(unsorted_index)
          expect(result.map { |r| r[:file] }).to eq(%w[f1 f2])
          expect(file_io.sorted).to be true
        end
      end

      context "when pubid_class is not specified" do
        let(:pubid_class) { nil }
        subject { file_io.deserialize_pubid(index) }

        it "returns original index values" do
          expect(subject.first[:id]).to eq(index.first[:id])
        end

        it "sorted remains false" do
          file_io.deserialize_pubid(index)
          expect(file_io.sorted).to be false
        end
      end
    end

    # relaton#939: row order is load-bearing — a first-match consumer takes the
    # first row — and `sort_by` is not stable. Two rows sharing a root number
    # (two editions of one document) could come out in either order on two
    # loads of the same file, flipping the edition the consumer picks.
    context "row order (relaton#939)" do
      let(:pubid_class) { TestIdentifier }
      let(:rows) do
        [
          { id: { publisher: "ISO", number: 2, edition: "6.0" }, file: "f-6.0" },
          { id: { publisher: "ISO", number: 1 }, file: "f1" },
          { id: { publisher: "ISO", number: 2, edition: "1.0" }, file: "f-1.0" },
        ]
      end

      it "loads rows sharing a root number in the published order" do
        file_io = described_class.new("iso", filename: "index.yaml", pubid_class: TestIdentifier)

        expect(file_io.deserialize_pubid(rows).map { |r| r[:file] })
          .to eq %w[f1 f-6.0 f-1.0]
      end

      it "saves published rows in that same order" do
        file_io = described_class.new("iso", filename: "index.yaml", pubid_class: TestIdentifier)
        parsed = rows.map { |r| { id: TestIdentifier.create(**r[:id]), file: r[:file] } }

        expect(file_io.sort_structured_index(parsed).map { |r| r[:file] })
          .to eq %w[f1 f-6.0 f-1.0]
      end

      it "keeps the order through a save and a load" do
        dir = Dir.mktmpdir("relaton-index-order")
        path = File.join(dir, "index.yaml")
        file_io = described_class.new("iso", filename: path, pubid_class: TestIdentifier)
        parsed = rows.map { |r| { id: TestIdentifier.create(**r[:id]), file: r[:file] } }

        file_io.save(parsed)

        expect(file_io.read_file.map { |r| r[:file] }).to eq %w[f1 f-6.0 f-1.0]
      ensure
        FileUtils.remove_entry(dir) if dir
      end

      it "keeps the order of raw rows sharing a key through save_raw" do
        dir = Dir.mktmpdir("relaton-index-order")
        path = File.join(dir, "index.yaml")
        file_io = described_class.new("iso", filename: path, pubid_class: TestIdentifier)
        keys = rows.map { |r| r[:id][:number].to_s }

        file_io.save_raw(keys, rows)
        loaded = Yeptris::Psych.safe_load(File.read(path), permitted_classes: [Symbol])

        expect(loaded.map { |r| r[:file] }).to eq %w[f1 f-6.0 f-1.0]
      ensure
        FileUtils.remove_entry(dir) if dir
      end
    end

    context "#read" do
      it "without url" do
        fio = described_class.new("iso", filename: "index.yaml")
        expect(fio).to receive(:read_file).and_return :index
        expect(fio.read).to be :index
      end

      context "with url" do
        subject { described_class.new("iso", url: "url", filename: "index.yaml") }

        it "index file exists and actual" do
          expect(subject).to receive(:check_file).and_return :index
          expect(subject.read).to be :index
        end

        it "index file doesn't exist or not actual" do
          expect(subject).to receive(:check_file).and_return nil
          expect(subject).to receive(:fetch_and_save).and_return :index
          expect(subject.read).to be :index
        end
      end

      it "fails to read file" do
        subject.instance_variable_set(:@url, true)
        expect(subject).to receive(:read_file).and_return nil
        expect(subject.read).to eq []
      end

      it "threadsafe" do
        expect_any_instance_of(described_class).to receive(:fetch_and_save) do
          sleep 0.1
          expect_any_instance_of(described_class).to receive(:check_file).and_return []
          []
        end

        Array.new(2) do
          Thread.new do
            described_class.new("iso", url: "url", filename: "index.yaml").read
          end
        end.each(&:join)
      end
    end

    context "#check_file" do
      it "index file doesn't exist" do
        expect(Relaton::Index::FileStorage).to receive(:ctime).with("index.yaml").and_return nil
        expect(subject).not_to receive(:read_file)
        expect(subject.check_file).to be nil
      end

      it "index file not actual" do
        expect(Relaton::Index::FileStorage).to receive(:ctime).with("index.yaml").and_return Time.now - 86400
        expect(subject).not_to receive(:read_file)
        expect(subject.check_file).to be nil
      end

      it "index file exists and actual" do
        expect(Relaton::Index::FileStorage).to receive(:ctime).with("index.yaml").and_return Time.now
        expect(subject).to receive(:read_file).and_return :index
        expect(subject.check_file).to be :index
      end
    end

    context "#check_basic_format" do
      it "correct" do
        index = [{ file: "data/1.yaml", id: { type: "TR", number: "1234" } }]
        expect(subject.check_basic_format(index)).to be true
      end

      it "incorrect" do
        index = [{ id: "1234" }]
        expect(subject.check_basic_format(index)).to be false
      end

      it "index is not array" do
        expect(subject.check_basic_format(nil)).to be false
      end
    end

    context "#fetch_and_save" do
      before do
        subject.instance_variable_set(:@url, "https://url.io/index.zip")

        zipped = File.binread(index_file)
        expect(Net::HTTP).to receive(:get).with(kind_of(URI::HTTPS)).and_return(zipped)
      end

      let(:index_file) { "assets/index1.zip" }
      let(:pubid_class) { nil }

      it "success" do
        index = [{ file: "data/1.yaml", id: 1 }]
        expect(subject).to receive(:save).with(index)
        expect do
          expect(subject.fetch_and_save).to eq index
        end.to output(
          /\[relaton-iso\] INFO: Downloaded index from `https:\/\/url\.io\/index\.zip`/,
        ).to_stderr_from_any_process
      end

      context "when new index and pubid_class provided" do
        let(:pubid_class) { TestIdentifier }
        let(:index_file) { "assets/index2.zip" }

        it "returns id as desearialized pubid" do
          expect(subject.fetch_and_save).to eq(
            [{ file: "data/1.yaml", id: TestIdentifier.create(publisher: "ISO", number: 1) }])
        end
      end

      it "wrong index structure" do
        expect(subject).to receive(:save)
        expect(subject).to receive(:check_format).and_return false
        expect do
          expect(subject.fetch_and_save).to be_nil
        end.to output(/\[relaton-iso\] WARN: Wrong structure of newly downloaded file/).to_stderr_from_any_process
      end

      it "fails to parse yaml" do
        expect(Yeptris::Psych).to receive(:safe_load)
          .and_raise Yeptris::Psych::SyntaxError.new("", 1, 1, 0, nil, nil)
        expect do
          expect(subject.fetch_and_save).to be_nil
        end.to output(/YAML parsing error when reading newly downloaded file/).to_stderr_from_any_process
      end
    end

    context "#read_file" do
      it "file doesn't exist" do
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return nil
        expect(YAML).not_to receive(:safe_load)
        expect(subject.read_file).to be_nil
      end

      it "file exists" do
        yaml = [{ file: "data/1.yaml", id: { publisher: "ISO", number: 1 } }].to_yaml
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return yaml
        expect(subject.read_file).to eq [{ file: "data/1.yaml", id: TestIdentifier.create(publisher: "ISO", number: 1) }]
      end

      it "fail to load yaml" do
        wrong_yaml = "---\n- :id: :file: data/1.yaml\n"
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return wrong_yaml
        expect do
          expect(subject.read_file).to eq []
        end.to output(
          /\[relaton-iso\] WARN: YAML parsing error when reading file `index\.yaml`/,
        ).to_stderr_from_any_process
      end

      it "wrong index structure" do
        wrong_yaml = "---\n- :id: 1\n  :fl: data/1.yaml\n"
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return wrong_yaml
        expect do
          expect(subject.read_file).to eq []
        end.to output(
          include("[relaton-iso] WARN: Wrong structure of file `index.yaml`",
                  "[relaton-iso] WARN: Considering `index.yaml` file corrupt, removing it."),
        ).to_stderr_from_any_process
      end

      it "id pubid cannot read (not an id hash)" do
        yaml = [{ file: "data/1.yaml", id: "not-an-id" }].to_yaml
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return yaml
        expect do
          expect(subject.read_file).to eq []
        end.to output(
          include("[relaton-iso] WARN: Wrong structure of file `index.yaml`"),
        ).to_stderr_from_any_process
      end

      # lutaml's Complement keeps the attributes the pubid class does not
      # model and merges them back on `to_hash`, so such an id round-trips
      # and the row is kept (its unknown fields are on `id.complement`).
      it "keeps a row whose id carries attributes the pubid class does not model" do
        yaml = [{ file: "data/1.yaml", id: { bogus: "x", number: "1" } }].to_yaml
        expect(Relaton::Index::FileStorage).to receive(:read).with("index.yaml").and_return yaml
        index = subject.read_file
        expect(index.size).to eq 1
        expect(index.first[:id].complement.unknown_fields).to eq(bogus: "x")
      end
    end

    context "#warn_local_index_error" do
      it "URL is set" do
        subject.instance_variable_set(:@url, "url")
        expect do
          expect(subject.warn_local_index_error("Wrong")).to be_nil
        end.to output(
          include("[relaton-iso] WARN: Wrong file `index.yaml`",
                  "[relaton-iso] WARN: Considering `index.yaml` file corrupt, re-downloading from `url`"),
        ).to_stderr_from_any_process
      end

      it "URL is not set" do
        expect(subject).to receive(:remove).and_return []
        expect do
          expect(subject.warn_local_index_error("Corrupt")).to eq []
        end.to output(
          include("[relaton-iso] WARN: Corrupt file `index.yaml`",
                  "[relaton-iso] WARN: Considering `index.yaml` file corrupt, removing it."),
        ).to_stderr_from_any_process
      end
    end

    context "#check_format" do
      it "accepts a well-formed index (id/file hashes)" do
        index = [{ file: "data/1.yaml", id: { publisher: "ISO", number: "1" } }]
        expect(subject.check_format(index)).to be true
      end

      it "incorrect basic structure" do
        expect(subject.check_format([{ id: "1234" }])).to be false
      end

      it "incorrect type" do
        expect(subject.check_format([:id])).to be false
      end
    end

    context "#deserialize_id" do
      it "returns the deserialized id when pubid understands it" do
        expect(subject.deserialize_id({ publisher: "ISO", number: "1" }))
          .to eq(TestIdentifier.create(publisher: "ISO", number: 1))
      end

      it "raises when an id is not a hash pubid can read" do
        expect { subject.deserialize_id("not an id") }
          .to raise_error(Relaton::Index::FileIO::InvalidIndexError)
      end

      it "keeps unknown attributes on the deserialized id's complement" do
        id = subject.deserialize_id({ bogus: "x", number: "1" })
        expect(id.number).to eq "1"
        expect(id.complement.unknown_fields).to eq(bogus: "x")
      end
    end

    context "#save" do
      it "sorts by pubid number when pubid_class is set" do
        expected_yaml = "---\n- :id:\n    publisher: ISO\n    number: '1'\n  :file: data/1.yaml\n" \
                        "- :id:\n    publisher: ISO\n    number: '2'\n  :file: data/2.yaml\n"
        expect(Relaton::Index::FileStorage).to receive(:write).with("index.yaml", expected_yaml)
        subject.save [
          { id: TestIdentifier.create(publisher: "ISO", number: 2), file: "data/2.yaml" },
          { id: TestIdentifier.create(publisher: "ISO", number: 1), file: "data/1.yaml" },
        ]
      end

      context "when pubid_class is nil" do
        let(:pubid_class) { nil }

        it "preserves original order" do
          expected_yaml = [{ id: "ISO 2", file: "data/2.yaml" }, { id: "ISO 1", file: "data/1.yaml" }].to_yaml
          expect(Relaton::Index::FileStorage).to receive(:write).with("index.yaml", expected_yaml)
          subject.save [
            { id: "ISO 2", file: "data/2.yaml" },
            { id: "ISO 1", file: "data/1.yaml" },
          ]
        end
      end
    end

    it "#remove" do
      expect(Relaton::Index::FileStorage).to receive(:remove).with("index.yaml")
      subject.remove
    end
  end
end

    context "#read_raw (relaton#242 stopgap: raw rows + sidecar, lazy pubids)" do
      subject do
        subj = Relaton::Index::FileIO.new("iso", filename: "index.yaml", pubid_class: TestIdentifier)
        subj.instance_variable_set(:@file, path)
        subj
      end

      let(:dir) { Dir.mktmpdir }
      let(:path) { File.join(dir, "index.yaml") }
      let(:sidecar) { "#{path}.ms" }

      before do
        File.write(path, [{ id: { publisher: "ISO", number: 2 }, file: "f2" },
                          { id: { publisher: "ISO", number: 1 }, file: "f1" }].to_yaml)
      end

      after { FileUtils.remove_entry(dir) }

      it "returns rows as raw hashes with precomputed root-number keys, sorted" do
        keys, rows = subject.read_raw
        expect(keys).to eq(%w[1 2])
        expect(rows.map { |r| r[:file] }).to eq(%w[f1 f2])
        expect(rows.first[:id]).to be_a(Hash)
      end

      it "does not rewrite the sidecar while the yaml is unchanged" do
        subject.read_raw
        first = File.mtime(sidecar)
        subject.read_raw
        expect(File.mtime(sidecar)).to eq first
        keys, rows = subject.read_raw
        expect(keys).to eq(%w[1 2])
        expect(rows.map { |r| r[:file] }).to eq(%w[f1 f2])
      end

      it "reports a corrupt yaml instead of raising" do
        subject.read_raw
        File.write(path, "garbage: [")
        keys, rows = subject.read_raw
        expect(keys).to eq([])
        expect(rows).to eq([])
      end

      it "rebuilds the sidecar when the yaml is newer" do
        subject.read_raw
        File.write(path, [{ id: { publisher: "ISO", number: 3 }, file: "f3" }].to_yaml)
        keys, rows = subject.read_raw
        expect(keys).to eq(%w[3])
        expect(rows.first[:file]).to eq "f3"
      end

      it "drops an unreadable sidecar and rebuilds from the yaml" do
        subject.read_raw
        File.binwrite(sidecar, "\x04\x08not-a-marshal-payload")
        keys, rows = subject.read_raw
        expect(keys).to eq(%w[1 2])
      end

      it "computes the sort key from the root, clustering a supplement with its base" do
        File.write(path, [{ id: { publisher: "ISO", number: 1 }, file: "f1" },
                          { id: { publisher: "ISO", number: 7 }, file: "amd7" }].to_yaml)
        keys, = subject.read_raw
        # number 7 is the supplement's own number; without pubid objects the
        # raw hash cannot walk `.base`, so keys come from the one-time
        # materialization at sidecar-build time.
        expect(keys).to eq(%w[1 7])
      end
    end

describe Relaton::Index::FileIO, "#download_tuples" do
  it "warns when the SQLite build cannot download the index" do
    file_io = described_class.new("iso", url: "https://url.io/index.zip", filename: "index.yaml")
    allow(Net::HTTP).to receive(:get).and_raise(SocketError, "offline")
    expect do
      expect(file_io.send(:download_tuples)).to be_nil
    end.to output(
      /\[relaton-iso\] WARN: SQLite index build failed \(offline\); falling back/,
    ).to_stderr_from_any_process
  end
end

describe Relaton::Index::FileIO, "#with_file_lock (cross-Ractor OS lock, relaton#877)" do
  let(:dir) { Dir.mktmpdir }
  let(:fio) { described_class.new(dir, filename: File.join(dir, "index.yaml")) }

  after { FileUtils.remove_entry(dir) }

  it "holds an exclusive flock on the sibling lock file inside the lock" do
    fio.send(:with_file_lock) do
      File.open("#{fio.file}.lock") do |other|
        expect(other.flock(File::LOCK_EX | File::LOCK_NB)).to be false
      end
    end

    File.open("#{fio.file}.lock") do |other|
      expect(other.flock(File::LOCK_EX | File::LOCK_NB)).to be_truthy
    end
  end

  it "runs the block unlocked when the lock file cannot be opened" do
    allow(File).to receive(:open).and_call_original
    allow(File).to receive(:open).with("#{fio.file}.lock", anything, anything)
      .and_raise(Errno::EACCES)

    expect(fio.send(:with_file_lock) { :ok }).to eq :ok
  end
end
