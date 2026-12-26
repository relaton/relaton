describe Relaton::Eu::DataFetcher, :no_index_fixture do
  around do |example|
    Dir.mktmpdir("relaton-eu-crawl") do |dir|
      @dir = dir
      Dir.chdir(dir) { example.run }
    end
  end

  before { stub_cellar }

  def crawl(**opts)
    described_class.fetch("eu-cellar", output: "data", format: "yaml", **opts)
  end

  def index_rows
    YAML.safe_load_file("#{Relaton::Eu::INDEXFILE}.yaml", permitted_classes: [Symbol])
  end

  it "rejects an unknown source" do
    expect { described_class.new("data", "yaml").fetch("eur-lex") }
      .to raise_error ArgumentError, /eu-cellar/
  end

  def cellar_requests(pattern)
    a_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).with do |req|
      URI.decode_www_form(req.uri.query).to_h.fetch("query").match?(pattern)
    end
  end

  it "asks CELLAR for every year from 1952: a count, then the pages" do
    crawl
    years = Date.today.year - 1952 + 1
    expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(years)
    expect(cellar_requests(/OFFSET 0\b/)).to have_been_made.times(years)
  end

  # Every fixture year is shorter than a 1,000-row page, so the page size is
  # cut to 2: 2016 (5 works) then takes three pages.
  it "reads a year page by page" do
    stub_const "Relaton::Eu::Cellar::ROWS", 2
    crawl
    expect(index_rows.size).to eq 10
    expect(cellar_requests(/resource_legal_year "2016".*OFFSET (0|2|4)\b/m))
      .to have_been_made.times(3)
    expect(cellar_requests(/OFFSET 6\b/)).not_to have_been_made
  end

  it "writes one file per act, named after the act identifier" do
    crawl
    expect(Dir["data/*.yaml"].map { |f| File.basename f }.sort).to eq %w[
      eu-decision-1082-2013.yaml eu-decision-2013-252.yaml
      eu-decision-2016-245.yaml eu-decision-252-2013.yaml
      eu-directive-1993-42.yaml eu-directive-2016-680.yaml
      eu-regulation-1227-2011.yaml eu-regulation-2016-1356.yaml
      eu-regulation-2016-679.yaml eu-regulation-no-2015-1968.yaml
    ]
  end

  it "writes documents the generic model reads back" do
    crawl
    item = Relaton::Bib::Item.from_yaml File.read("data/eu-regulation-1227-2011.yaml")
    expect(item.docidentifier.first.content).to eq "EU Regulation 1227/2011"
  end

  it "indexes each act under its pubid" do
    crawl
    rows = index_rows
    expect(rows.size).to eq 10
    row = rows.find { |r| r[:file] == "data/eu-regulation-1227-2011.yaml" }
    expect(row[:id]).to eq("_type" => "pubid:eu:regulation", "number" => "1227",
                           "year" => "2011")
  end

  it "keeps the print order in the index row of a number-first decision" do
    crawl
    row = index_rows.find { |r| r[:file] == "data/eu-decision-1082-2013.yaml" }
    expect(row[:id]).to include("number" => "1082", "year" => "2013",
                                "number_first" => true)
  end

  # The ratio guard of `prune_unwritten` (90 %) is core's; with ten acts
  # one stale file is above it, so the ratio is lowered here. What this
  # checks is that the crawl records every file it writes.
  it "records each file it writes, so a prune deletes only a stale one" do
    FileUtils.mkdir_p "data"
    File.write "data/eu-regulation-1-1999.yaml", "old"
    fetcher = described_class.new("data", "yaml")
    fetcher.prune = true
    fetcher.fetch("eu-cellar")
    expect(fetcher.prune_unwritten(min_ratio: 0.5)).to eq ["data/eu-regulation-1-1999.yaml"]
    expect(Dir["data/*.yaml"].size).to eq 10
  end

  it "starts from an empty index: a row of an earlier run does not stay" do
    File.write "#{Relaton::Eu::INDEXFILE}.yaml", [
      { id: { "_type" => "pubid:eu:regulation", "number" => "1", "year" => "1999" },
        file: "data/eu-regulation-1-1999.yaml" },
    ].to_yaml
    crawl
    expect(index_rows.map { |r| r[:file] }).not_to include "data/eu-regulation-1-1999.yaml"
    expect(index_rows.size).to eq 10
  end

  # One act, two works whose titles print the pair in opposite orders: the
  # printed ids differ, the act does not.
  it "keeps one work of an act whose works print it in two orders" do
    twin = CellarStub.rows("2013").find { |b| b.dig("celex", "value") == "32013D1082" }.merge(
      "celex" => { "value" => "32013D1082(99)" },
      "titles" => { "value" => "ENG|Decision 2013/1082/EU of the European Parliament" },
    )
    rows = ->(year) { year == "2013" ? CellarStub.rows(year) + [twin] : CellarStub.rows(year) }
    stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
      .to_return { |req| CellarStub.response(req, rows: rows) }
    crawl
    expect(index_rows.count { |r| r[:id]["number"] == "1082" }).to eq 1
    expect(Dir["data/eu-decision-*1082*.yaml"]).to eq ["data/eu-decision-1082-2013.yaml"]
  end

  it "reports a covered ELI that pubid cannot read" do
    bad = CellarStub.rows("2011").find { |b| b.dig("celex", "value") == "32011R1227" }
                    .merge("eli" => { "value" => "http://data.europa.eu/eli/reg/2011/0/oj" })
    rows = ->(year) { year == "2011" ? [bad] : CellarStub.rows(year) }
    stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
      .to_return { |req| CellarStub.response(req, rows: rows) }
    expect(Relaton::Eu::Util).to receive(:error).with(%r{CELEX 32011R1227: pubid cannot read ELI `http://data.europa.eu/eli/reg/2011/0/oj`})
    crawl
    expect(File.exist?("data/eu-regulation-1227-2011.yaml")).to be false
  end

  # On 2026-12-26 a full crawl read a count and pages from one incomplete
  # replica: they agreed, and the prune deleted three acts in force.
  context "when a year read from an incomplete replica misses an act" do
    let(:celex) { "32016R0679" }
    let(:file) { "data/eu-regulation-2016-679.yaml" }
    let(:act) { CellarStub.rows("2016").find { |row| celex_of(row) == celex } }

    def celex_of(row)
      row.dig("celex", "value")
    end

    def rows_without(celexes)
      lambda do |year|
        CellarStub.rows(year).reject { |row| celexes.include? celex_of(row) }
      end
    end

    def record_lookups(answers)
      @lookups = []
      lambda do |celexes|
        @lookups << celexes
        answers.size > 1 ? answers.shift : answers.first
      end
    end

    def stub_replicas(*answers, missing: [celex])
      served = { rows: rows_without(missing), lookup: record_lookups(answers) }
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
        .to_return { |req| CellarStub.response(req, **served) }
    end

    def with_docid(type, content)
      { "docidentifier" => [{ "type" => type, "content" => content }] }.to_yaml
    end

    def crawl_xml(**opts)
      described_class.fetch("eu-cellar", output: "xml", format: "xml", **opts)
    end

    def indexed_files
      index_rows.map { |row| row[:file] }
    end

    before do
      crawl
      File.delete described_class::SINCE_FILE, "#{Relaton::Eu::INDEXFILE}.yaml"
      Relaton::Index.pool.instance_variable_get(:@pool).delete(:EU)
      allow(Relaton.logger_pool).to receive(:warn)
    end

    it "keeps the file and the index row of an act that a lookup finds" do
      stub_replicas [act]
      crawl prune: true
      expect(@lookups).to eq [[celex]]
      expect(File.exist?(file)).to be true
      expect(indexed_files).to include file
      expect(index_rows.size).to eq 10
      expect(Relaton.logger_pool).to have_received(:warn).once
        .with(/found 1 act.*: #{celex}\b/, any_args)
    end

    it "asks again until a replica gives the act" do
      stub_replicas [], [], [act]
      crawl prune: true
      expect(@lookups.size).to eq 3
      expect(File.exist?(file)).to be true
      expect(indexed_files).to include file
    end

    it "prunes the file of an act that no attempt finds" do
      stub_replicas []
      crawl prune: true
      expect(@lookups).to eq [[celex]] * 20
      expect(File.exist?(file)).to be false
      expect(indexed_files).not_to include file
      expect(Relaton.logger_pool).to have_received(:warn).once
        .with(/gave no act for 1 CELEX.*prune.*: #{celex}\b/, any_args)
    end

    it "keeps the found act and prunes the other" do
      stub_const "Relaton::Core::DataFetcher::MIN_WRITTEN_RATIO", 0.5
      stub_replicas [act], [], missing: [celex, "32016L0680"]
      crawl prune: true
      expect(@lookups.first).to contain_exactly(celex, "32016L0680")
      expect(@lookups.drop(1)).to eq [["32016L0680"]] * 19
      expect(File.exist?(file)).to be true
      expect(File.exist?("data/eu-directive-2016-680.yaml")).to be false
      expect(index_rows.size).to eq 9
    end

    it "prunes the file of a found work that has no ELI" do
      stub_replicas [act.except("eli")]
      crawl prune: true
      expect(@lookups.size).to eq 1
      expect(File.exist?(file)).to be false
      expect(index_rows.size).to eq 9
    end

    it "does not look up an act that this run wrote to another file" do
      FileUtils.cp file, "data/old-name.yaml"
      stub_replicas [act], missing: []
      crawl prune: true
      expect(@lookups).to be_empty
      expect(File.exist?("data/old-name.yaml")).to be false
      expect(File.exist?(file)).to be true
    end

    it "sends no lookup without a prune" do
      stub_replicas [act]
      crawl
      expect(@lookups).to be_empty
      expect(File.exist?(file)).to be true
    end

    it "sends no lookup when the run wrote every file" do
      stub_replicas [act], missing: []
      crawl prune: true
      expect(@lookups).to be_empty
    end

    it "sends no lookup when too few files were written for a prune" do
      stub_replicas [act], missing: [celex, "32016L0680"]
      crawl prune: true
      expect(@lookups).to be_empty
      expect(Dir["data/*.yaml"].size).to eq 10
    end

    it "sends no lookup for a format other than YAML" do
      crawl_xml
      Relaton::Index.pool.instance_variable_get(:@pool).delete(:EU)
      stub_replicas [act]
      crawl_xml prune: true
      expect(@lookups).to be_empty
      expect(Dir["xml/*.xml"].size).to eq 9
    end

    it "raises before the index and the prune when a lookup fails" do
      stub_replicas [act]
      good = CellarStub.method(:response)
      allow(CellarStub).to receive(:response) do |req, **opts|
        next { status: 400 } if req.uri.query.include?("VALUES")

        good.call(req, **opts)
      end
      expect { crawl prune: true }
        .to raise_error Relaton::RequestError, /HTTP 400 for 1 CELEX/
      expect(File.exist?(file)).to be true
      expect(File.exist?("#{Relaton::Eu::INDEXFILE}.yaml")).to be false
      expect(File.exist?(described_class::SINCE_FILE)).to be false
    end

    [
      ["is not YAML", "docidentifier: ["],
      ["is not UTF-8", "docidentifier: \xFF"],
      ["holds no document", "old"],
      ["has no docidentifier", "title: []"],
      ["has a malformed docidentifier", "docidentifier: [5, null]"],
    ].each do |reason, content|
      it "prunes a stale file that #{reason}, with no lookup" do
        File.write file, content
        stub_replicas [act]
        crawl prune: true
        expect(@lookups).to be_empty
        expect(File.exist?(file)).to be false
      end
    end

    [["EU", "EU Regulation 2016/679"],
     ["CELEX", 'CELEX 32016R0679" } #']].each do |type, content|
      it "prunes a file with only the #{type} id `#{content}`, no lookup" do
        File.write file, with_docid(type, content)
        stub_replicas [act]
        crawl prune: true
        expect(@lookups).to be_empty
        expect(File.exist?(file)).to be false
      end
    end
  end

  context "with the time of the last run" do
    let(:full_run) { Time.utc(2026, 11, 1, 6, 30) }
    let(:update_run) { Time.utc(2026, 11, 8, 6, 30) }

    def run_at(time, source, **opts)
      allow(Time).to receive(:now).and_return(time)
      described_class.fetch(source, output: "data", format: "yaml", **opts)
    end

    def cellar_row(celex)
      Dir[File.join(CellarStub::FIXTURES, "*.json")].lazy
        .flat_map { |f| CellarStub.rows(File.basename(f, ".json")) }
        .find { |b| b.dig("celex", "value") == celex }
    end

    def stub_modified(rows)
      @since = []
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).to_return do |req|
        CellarStub.response(req, modified: ->(since) { (@since << since) && rows })
      end
    end

    it "writes the start time of a full crawl" do
      run_at full_run, "eu-cellar"
      expect(File.read(described_class::SINCE_FILE)).to eq "2026-11-01T06:30:00Z\n"
    end

    context "when only the changed works are read (eu-cellar-updates)" do
      let(:changed) do
        cellar_row("32011R1227").merge("inforce" => { "value" => "0" })
      end

      before { run_at full_run, "eu-cellar" }

      it "asks for the works changed since seven days before the last run" do
        stub_modified [changed]
        WebMock::RequestRegistry.instance.reset! # forget the full crawl
        run_at update_run, "eu-cellar-updates"
        expect(@since.uniq).to eq ["2026-10-25T06:30:00Z"]
        expect(cellar_requests(/resource_legal_year/)).not_to have_been_made
      end

      it "rewrites a changed act and keeps every other act" do
        stub_modified [changed]
        run_at update_run, "eu-cellar-updates"
        item = Relaton::Bib::Item.from_yaml File.read("data/eu-regulation-1227-2011.yaml")
        expect(item.status.stage.content).to eq "not-in-force"
        expect(Dir["data/*.yaml"].size).to eq 10
        expect(index_rows.size).to eq 10
      end

      it "adds a new act to the index it read" do
        File.delete "data/eu-regulation-2016-679.yaml"
        File.write "#{Relaton::Eu::INDEXFILE}.yaml",
                   index_rows.reject { |r| r[:file] == "data/eu-regulation-2016-679.yaml" }.to_yaml
        stub_modified [cellar_row("32016R0679")]
        run_at update_run, "eu-cellar-updates"
        expect(index_rows.size).to eq 10
        expect(index_rows.map { |r| r[:file] }).to include "data/eu-regulation-2016-679.yaml"
      end

      it "writes the start time of the update run" do
        stub_modified []
        run_at update_run, "eu-cellar-updates"
        expect(File.read(described_class::SINCE_FILE)).to eq "2026-11-08T06:30:00Z\n"
      end

      it "raises when it reads fewer changed works than CELLAR counts" do
        stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).to_return do |req|
          query = URI.decode_www_form(req.uri.query).to_h.fetch("query")
          rows = query.include?("COUNT(DISTINCT") ? [changed, changed] : [changed]
          CellarStub.response(req, modified: ->(_) { rows })
        end
        expect { run_at update_run, "eu-cellar-updates" }
          .to raise_error Relaton::RequestError, /1 of 2 works changed since 2026-10-25T06:30:00Z/
        expect(File.read(described_class::SINCE_FILE)).to eq "2026-11-01T06:30:00Z\n"
      end

      context "when CELLAR answers from replicas of different ages" do
        let(:works) { [changed, cellar_row("32016R0679")] }

        def stub_replicas(*attempts)
          stub_answers(*attempts.transpose)
        end

        def stub_answers(counts, pages)
          stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
            .to_return do |req|
              answers = req.uri.query.include?("COUNT") ? counts : pages
              rows = answers.size > 1 ? answers.shift : answers.first
              CellarStub.response(req, modified: ->(_) { rows })
            end
        end

        def last_run
          File.read(described_class::SINCE_FILE).strip
        end

        def written_celexes
          celexes = []
          allow(Relaton::Eu::Parser).to receive(:new)
            .and_wrap_original do |new, row|
              celexes << row.dig("celex", "value")
              new.call(row)
            end
          yield
          celexes
        end

        before do
          WebMock::RequestRegistry.instance.reset!
          allow(Relaton.logger_pool).to receive(:warn)
        end

        it "reads the scope again when the page is older than the count" do
          stub_replicas [works, []], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016R0679]
          expect(Relaton.logger_pool).to have_received(:warn).once
            .with(/0 of 2 works changed since 2026-10-25T06:30:00Z/, any_args)
          expect(last_run).to eq "2026-11-08T06:30:00Z"
        end

        it "hands on no row of an attempt that read too few works" do
          stub_replicas [works, works.first(1)], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016R0679]
          expect(Relaton.logger_pool).not_to have_received(:warn)
            .with(/same act/, any_args)
        end

        it "does not accept a count and a page that are both older" do
          stub_replicas [works, []], [[], []], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016R0679]
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(3)
        end

        it "reads the scope again when the count is older than the page" do
          stub_replicas [works.first(1), works], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016R0679]
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(2)
        end

        it "does not count a work twice that two pages give" do
          stub_const "Relaton::Eu::Cellar::ROWS", 2
          three = works.dup.insert(1, cellar_row("32016L0680"))
          mixed = [works.first, works.first, works.last]
          stub_replicas [three, mixed], [three, mixed], [three, three]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016L0680 32016R0679]
        end

        it "joins the pages that different attempts read" do
          stub_const "Relaton::Eu::Cellar::ROWS", 2
          celexes = %w[32011R1227 32013D1082 32016L0680 32016R0679]
          fresh = celexes.map { |celex| cellar_row(celex) }
          old = fresh.values_at(0, 2, 3)
          stub_answers [fresh], [fresh, old, old, fresh, fresh, old]
          written = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(written).to eq celexes
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(2)
        end

        it "keeps more works than an older count until a new count agrees" do
          three = [changed, cellar_row("32016L0680"), cellar_row("32016R0679")]
          old = three.first(2)
          stub_replicas [old, three], [old, three], [three, three.first(1)]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016L0680 32016R0679]
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(3)
        end

        it "does not accept an older attempt after it read more works" do
          old = works.first(1)
          stub_replicas [old, works], [old, old], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016R0679]
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(3)
        end

        it "keeps a work that only an older page gives, with a warning" do
          three = [*works, cellar_row("32016L0680")]
          stub_replicas [works, three], [works, works]
          celexes = written_celexes { run_at update_run, "eu-cellar-updates" }
          expect(celexes).to eq %w[32011R1227 32016L0680 32016R0679]
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(10)
          expect(Relaton.logger_pool).to have_received(:warn).once
            .with(/3 of 2 works changed since .*, kept all 3/, any_args)
          expect(last_run).to eq "2026-11-08T06:30:00Z"
        end

        it "raises when no attempt agrees with a count that is too small" do
          stub_replicas [works.first(1), works]
          expect { run_at update_run, "eu-cellar-updates" }
            .to raise_error Relaton::RequestError, /2 of 1 works changed since/
          expect(last_run).to eq "2026-11-01T06:30:00Z"
        end

        it "raises when an attempt agrees only with a count that grew" do
          old = works.first(1)
          three = [*works, cellar_row("32016L0680")]
          stub_replicas [old, three], [old, old], [works, three]
          expect { run_at update_run, "eu-cellar-updates" }
            .to raise_error Relaton::RequestError, /3 of 2 works changed since/
          expect(last_run).to eq "2026-11-01T06:30:00Z"
        end

        it "reports the works that all attempts read together" do
          three = [*works, cellar_row("32016L0680")]
          stub_replicas [three, works.first(1)], [three, works.last(1)]
          expect { run_at update_run, "eu-cellar-updates" }
            .to raise_error Relaton::RequestError, /2 of 3 works changed since/
        end

        it "raises when no attempt reads every work" do
          stub_replicas [works, works.first(1)]
          expect { run_at update_run, "eu-cellar-updates" }
            .to raise_error Relaton::RequestError, /1 of 2 works changed since/
          expect(cellar_requests(/COUNT\(DISTINCT/)).to have_been_made.times(10)
          expect(last_run).to eq "2026-11-01T06:30:00Z"
        end
      end

      # A prune would delete every act the update run did not touch.
      it "refuses to prune" do
        expect { run_at update_run, "eu-cellar-updates", prune: true }
          .to raise_error ArgumentError, /prune/
        expect(Dir["data/*.yaml"].size).to eq 10
      end
    end

    it "raises an update run with no time of a last run" do
      expect { run_at update_run, "eu-cellar-updates" }
        .to raise_error ArgumentError, /#{described_class::SINCE_FILE}.*eu-cellar/
    end
  end

  context "when CELLAR fails" do
    before { allow_any_instance_of(Relaton::Eu::Cellar).to receive(:sleep) }

    it "retries a server error" do
      calls = 0
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).to_return do |req|
        calls += 1
        calls == 1 ? { status: 503 } : CellarStub.response(req)
      end
      crawl
      expect(File.exist?("data/eu-regulation-1227-2011.yaml")).to be true
    end

    # CELLAR answered 502/504 for about a minute (relaton-data-eu run
    # 44824721036); the waits cover some minutes before the crawl gives up.
    it "waits longer after each failure" do
      waits = []
      allow_any_instance_of(Relaton::Eu::Cellar).to receive(:sleep) { |_, s| waits << s }
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
        .to_return(status: 504)
      expect { crawl }.to raise_error Relaton::RequestError, /after 5 attempts/
      expect(waits).to eq [15, 30, 60, 120]
    end

    it "raises before it writes the index when a page keeps failing" do
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
        .to_return(status: 503)
      expect { crawl prune: true }.to raise_error Relaton::RequestError, /CELLAR/
      expect(File.exist?("#{Relaton::Eu::INDEXFILE}.yaml")).to be false
    end

    it "raises when a year reads fewer works than CELLAR counts" do
      short = ->(year) { year == "2016" ? CellarStub.rows(year).first(3) : CellarStub.rows(year) }
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).to_return do |req|
        query = URI.decode_www_form(req.uri.query).to_h.fetch("query")
        query.include?("COUNT(DISTINCT") ? CellarStub.response(req) : CellarStub.response(req, rows: short)
      end
      expect { crawl prune: true }.to raise_error Relaton::RequestError, /3 of 5 works for year 2016/
      expect(File.exist?("#{Relaton::Eu::INDEXFILE}.yaml")).to be false
    end

    it "raises on an answer Virtuoso marks incomplete" do
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o).to_return do |req|
        CellarStub.response(req).merge(
          headers: { "Content-Type" => "application/sparql-results+json",
                     "X-SQL-State" => "S1TAT", "X-SQL-Message" => "RC...: Returning incomplete results" },
        )
      end
      expect { crawl }.to raise_error Relaton::RequestError, /incomplete for year 1952 count: S1TAT/
    end

    it "raises on an answer it cannot retry" do
      stub_request(:get, /#{Regexp.escape Relaton::Eu::Cellar::URL}/o)
        .to_return(status: 400)
      expect { crawl }.to raise_error Relaton::RequestError, /HTTP 400/
    end
  end
end
