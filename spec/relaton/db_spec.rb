RSpec.describe Relaton::Db do
  before(:each) do |example|
    # Relaton::Db.instance_variable_set :@configuration, nil
    FileUtils.rm_rf %w[testcache testcache2]

    if example.metadata[:vcr]
      # Force to download index file
      require "relaton/index"
      allow_any_instance_of(Relaton::Index::Type)
        .to receive(:actual?).and_return(false)
      allow_any_instance_of(Relaton::Index::FileIO)
        .to receive(:check_file).and_return(nil)
    end
  end

  subject { Relaton::Db.new nil, nil }

  context "instance methods" do
    context "#search_edition_year" do
      it "create bibitem from XML content" do
        processor = Relaton::Db::Registry.instance[:relaton_iso]
        xml = '<bibdata><docidentifier type="ISO" primary="true">' \
              "ISO 123</docidentifier></bibdata>"
        item = subject.send :search_edition_year, processor, xml, nil, nil
        expect(item).to be_instance_of Relaton::Iso::ItemData
      end
    end

    context "#new_bib_entry" do
      let(:db) { double "db" }
      before do
        expect(db).to receive(:read).with("ISO(ISO 123)")
          .and_return Relaton::Db::NotFound.new(fetched: Date.today.to_s)
        allow(db).to receive(:valid_entry?).with("ISO(ISO 123)", nil)
          .and_return true
      end

      it "warn if cached entry is not_found" do
        expect do
          expect(subject).to_not receive(:fetch_entry)
          entry = subject.send :new_bib_entry, "ISO 123", nil, {},
                               :relaton_iso, db: db, id: "ISO(ISO 123)"
          expect(entry).to be_nil
        end.to output(
          "[relaton-db] WARN: (ISO 123) not found in cache, " \
          "if you wish to ignore cache please use " \
          "`no-cache` option.\n",
        ).to_stderr_from_any_process
      end

      it "ignore cache" do
        expect(subject).to receive(:fetch_entry).with(
          "ISO 123", nil, { no_cache: true }, :relaton_iso,
          db: db, id: "ISO(ISO 123)"
        ).and_return :entry
        entry = subject.send(
          :new_bib_entry, "ISO 123", nil, { no_cache: true },
          :relaton_iso, db: db, id: "ISO(ISO 123)"
        )
        expect(entry).to be :entry
      end
    end

    context "not-found entry" do
      it "is a typed value with today's date" do
        expect(subject.send(:bib_entry, nil))
          .to eq Relaton::Db::NotFound.new(fetched: Date.today.to_s)
      end

      it "is not parsed from a marker string" do
        code = File.readlines(
          File.expand_path("../../lib/relaton/db.rb", __dir__),
        ).grep_v(/\A\s*#/).join
        expect(code).not_to include "not_found"
      end

      it "gives nil when there is no cache" do
        expect(Relaton::Iso::Bibliography).to receive(:get).and_return nil
        expect(subject.fetch("ISO 9999")).to be_nil
      end
    end

    context "#combine_doc" do
      it "retrun nil for BIPM documents" do
        code = double "code"
        expect(code).not_to receive(:split)
        expect(subject.send(:combine_doc, code, nil, {},
                            :relaton_bipm)).to be_nil
      end

      it "returns nil when no part of the reference resolves" do
        expect(subject).to receive(:check_bibliocache).twice.and_return(nil)
        expect(subject.send(:combine_doc, "UN/EDIFACT, D14.A", nil, {},
                            :relaton_un)).to be_nil
      end

      it "returns the combined document when a part resolves" do
        base = Relaton::Un::ItemData.new
        allow(subject).to receive(:check_bibliocache)
          .with("UN/EDIFACT", nil, {}, :relaton_un).and_return(base)
        allow(subject).to receive(:check_bibliocache)
          .with("UN/EDIFACT/D14.A", nil, {}, :relaton_un).and_return(nil)
        doc = subject.send(:combine_doc, "UN/EDIFACT, D14.A", nil, {},
                           :relaton_un)
        expect(doc.docidentifier.first.content).to eq "UN/EDIFACT, D14.A"
        expect(doc.relation.map(&:type)).to eq ["updates"]
        expect(doc.relation.first.bibitem).to be base
      end
    end

    context "#fetch_entry" do
      let(:db_cache) { double "db_cache" }
      let(:bib) do
        docid = Relaton::Bib::Docidentifier.new(content: "ISO 123:2020",
                                                type: "ISO", primary: true)
        Relaton::Iso::ItemData.new docidentifier: [docid]
      end

      before do
        expect(subject).to receive(:net_retry).with(
          "ISO 123", nil, kind_of(Hash),
          kind_of(Relaton::Iso::Processor), 1, nil, api: {}
        ).and_return bib
      end

      it "caches the document under the query and its own key" do
        expect(db_cache).to receive(:read).with(:key).and_return nil
        expect(db_cache).to receive(:store) do |key, entry, item_key:, etag:|
          expect(key).to be :key
          expect(entry).to include "ISO 123:2020"
          expect(item_key.to_s).to eq "ISO 123:2020"
          expect(etag).to be_nil # a flavor answer
        end
        entry = subject.send :fetch_entry, "ISO 123", nil, {}, :relaton_iso,
                             db: db_cache, id: :key
        expect(entry).to include "ISO 123:2020"
      end

      it "DbCache is undefined" do
        entry = subject.send :fetch_entry, "ISO 123", nil, {}, :relaton_iso
        expect(entry).to include "ISO 123:2020"
      end

      it "not using cache refreshes the cached entry" do
        expect(db_cache).not_to receive(:read)
        expect(db_cache).to receive(:store)
        entry = subject.send :fetch_entry, "ISO 123", nil, { no_cache: true },
                             :relaton_iso, db: db_cache, id: :key
        expect(entry).to include "ISO 123:2020"
      end
    end
  end

  # A flavor whose printed docid omits the edition keys each edition
  # apart, so one edition's fetch does not overwrite another's (relaton#408).
  context "editions the printed docid omits" do
    let(:db) { Relaton::Db.new "testcache", nil }

    def edition(item)
      item.edition.content
    end

    after { FileUtils.rm_rf "testcache" }

    context "IHO" do
      def iho_item(edition)
        docid = Relaton::Iho::Docidentifier.new(content: "IHO B-12",
                                                type: "IHO", primary: true)
        year = edition == "3.0.0" ? "2024" : "2018"
        published = Relaton::Bib::Date.new(type: "published", at: year)
        Relaton::Iho::ItemData.new(
          docidentifier: [docid], fetched: Date.today.to_s, date: [published],
          edition: Relaton::Bib::Edition.new(content: edition)
        )
      end

      it "answers a repeated date range from the cached edition" do
        2.times do
          bib = db.fetch "IHO B-12", nil, publication_date_after: "2020"
          expect(edition(bib)).to eq "3.0.0"
        end
        expect(Relaton::Iho::Bibliography).to have_received(:get).once
      end

      before do
        allow(Relaton::Iho::Bibliography).to receive(:get) do |ref, *|
          iho_item(ref.edition&.to_s || "3.0.0")
        end
      end

      it "keeps each edition apart" do
        expect(edition(db.fetch("IHO B-12 3.0.0"))).to eq "3.0.0"
        expect(edition(db.fetch("IHO B-12 2.0.3"))).to eq "2.0.3"
        expect(edition(db.fetch("IHO B-12 3.0.0"))).to eq "3.0.0"
        expect(edition(db.fetch("IHO B-12"))).to eq "3.0.0"
        expect(Relaton::Iho::Bibliography).to have_received(:get).exactly(3).times
      end

      it "answers an edition from the unqualified fetch's document" do
        expect(edition(db.fetch("IHO B-12"))).to eq "3.0.0"
        expect(edition(db.fetch("IHO B-12 3.0.0"))).to eq "3.0.0"
        expect(Relaton::Iho::Bibliography).to have_received(:get).once
      end
    end

    context "ECMA" do
      def ecma_item(edition)
        docid = Relaton::Ecma::Docidentifier.new(content: "ECMA-262",
                                                 type: "ECMA", primary: true)
        Relaton::Ecma::ItemData.new(
          docidentifier: [docid], fetched: Date.today.to_s,
          edition: Relaton::Bib::Edition.new(content: edition)
        )
      end

      before do
        allow(Relaton::Ecma::Bibliography).to receive(:get) do |ref, *|
          ecma_item(ref.edition&.to_s || "16")
        end
      end

      it "keeps each edition apart" do
        expect(edition(db.fetch("ECMA-262 ed16"))).to eq "16"
        expect(edition(db.fetch("ECMA-262 ed5"))).to eq "5"
        expect(edition(db.fetch("ECMA-262 ed16"))).to eq "16"
        expect(edition(db.fetch("ECMA-262"))).to eq "16"
      end
    end
  end

  context "pubid cache keys" do
    let(:db) { Relaton::Db.new "testcache", nil }

    def iso_item(id, published: nil)
      docid = Relaton::Bib::Docidentifier.new(content: id, type: "ISO",
                                              primary: true)
      date = []
      if published
        date << Relaton::Bib::Date.new(type: "published", at: published)
      end
      Relaton::Iso::ItemData.new(docidentifier: [docid], date: date,
                                 fetched: Date.today.to_s)
    end

    def doc_files
      Dir["testcache/v2/docs/**/*.xml"]
    end

    after { FileUtils.rm_rf "testcache" }

    it "keeps an undated query and its dated document in one file" do
      item = iso_item("ISO 19115-1:2014")
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .with(pubid_of("ISO 19115-1"), nil, {}).once.and_return item
      expect(db.fetch("ISO 19115-1").docidentifier.first.content)
        .to eq "ISO 19115-1:2014"
      expect(db.fetch("ISO 19115-1:2014").docidentifier.first.content)
        .to eq "ISO 19115-1:2014"
      expect(doc_files.size).to eq 1
    end

    # Each distinct range owns its answer (metanorma#659): the flavor is
    # asked once per range, but every range's row points at the same
    # edition file.
    it "writes one file for queries that differ only by date range" do
      expect(Relaton::Iso::Bibliography).to receive(:get).exactly(3).times
        .and_return iso_item("ISO 19115-1:2014", published: "2014-04-01")
      %w[2010 2012 2014].each do |after|
        bib = db.fetch "ISO 19115-1", nil, publication_date_after: after
        expect(bib.docidentifier.first.content).to eq "ISO 19115-1:2014"
      end
      expect(doc_files.size).to eq 1
    end

    it "does not answer a date range with an edition outside it" do
      expect(Relaton::Iso::Bibliography).to receive(:get).twice
        .and_return iso_item("ISO 19115-1:2014", published: "2014-04-01")
      db.fetch "ISO 19115-1", nil, publication_date_after: "2010"
      db.fetch "ISO 19115-1", nil, publication_date_after: "2020"
    end

    it "keeps the cached document when a no_cache fetch finds nothing" do
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .and_return(iso_item("ISO 19115-1:2014"), nil)
      db.fetch "ISO 19115-1:2014"
      db.fetch "ISO 19115-1:2014", nil, no_cache: true
      expect(db.fetch_db("ISO 19115-1:2014")).to be_instance_of Relaton::Iso::ItemData
    end

    it "does not raise for a reference the flavor reads as a miss" do
      expect(Relaton::Adobe::Bibliography).to receive(:get).and_return nil
      expect(db.fetch("Adobe Glyph List")).to be_nil
    end

    it "passes a reference the flavor's grammar cannot read to get as written" do
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .with("ISO 111111", nil, anything).and_return(nil)
      expect(db.fetch("ISO 111111")).to be_nil
    end

    it "keeps a fresh not_found of a dated query" do
      expect(Relaton::Iso::Bibliography).to receive(:get).once.and_return nil
      2.times { expect(db.fetch("ISO 9999", "2030")).to be_nil }
    end

    it "fetches a dated query again when its not_found is 60 days old" do
      expect(Relaton::Iso::Bibliography).to receive(:get).twice
        .and_return nil
      db.fetch "ISO 9999", "2030"
      Relaton::Db::Cache.new("testcache")[
        Pubid::Iso::Identifier.parse("ISO 9999:2030")
      ] = "not_found #{Date.today - 61}"
      db.fetch "ISO 9999", "2030"
    end

    # Db's Mutex is per process, so here only the store's file lock keeps
    # the cache consistent. All the rows go to one bucket (`iso/3000`): each
    # process adds its own parts there, and both fetch `ISO 3000`. The sleep
    # in `get` makes both processes miss and store at the same time.
    it "keeps one consistent cache when two processes fetch" do
      lists = [1, 2].map do |t|
        Array.new(8) { |i| "ISO 3000-#{(t * 10) + i}" }.unshift "ISO 3000"
      end
      refs = lists.flatten.uniq
      statuses, logs = run_children(lists.map { fetch_script _1 })
      expect(statuses).to all(be_success), logs.join("\n")

      rows = Relaton::Db::Cache.new("testcache").rows
      expect(rows.size).to eq refs.size * 2
      expect(rows.group_by { _1["file"] }.values.map(&:size))
        .to eq [2] * refs.size
      expect(doc_files.size).to eq refs.size

      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      refs.each do |ref|
        expect(db.fetch(ref).docidentifier.first.content).to eq "#{ref}:2014"
      end
    end

    # A child's script: fetch each reference through its own Db, with ISO's
    # `get` replaced (RSpec stubs do not reach a spawned process).
    def fetch_script(refs)
      <<~RUBY
        require "relaton/db"
        require "relaton/iso"
        Relaton::Iso::Bibliography.define_singleton_method(:get) do |code, *|
          sleep 0.02
          docid = Relaton::Bib::Docidentifier.new(
            content: "\#{code}:2014", type: "ISO", primary: true,
          )
          Relaton::Iso::ItemData.new(docidentifier: [docid],
                                     fetched: Date.today.to_s)
        end
        db = Relaton::Db.new #{File.expand_path('testcache').inspect}, nil
        start_barrier!
        #{refs.inspect}.each do |ref|
          bib = db.fetch ref
          id = bib && bib.docidentifier.first.content
          raise "\#{ref}: \#{id.inspect}" unless id == "\#{ref}:2014"
        end
      RUBY
    end

    it "keeps the string key for a processor with no pubid class" do
      processor = Relaton::Db::Registry.instance[:relaton_iso]
      allow(processor).to receive(:pubid_class).and_return nil
      allow(processor).to receive(:cache_key).and_return nil
      expect(Relaton::Iso::Bibliography).to receive(:get).once
        .and_return iso_item("ISO 123")
      2.times { db.fetch "ISO 123" }
      expect(Relaton::Db::Cache.new("testcache").rows.map { _1["key"] })
        .to eq ["ISO(ISO 123)"]
    end
  end

  context "#pub_date_in_range?" do
    let(:xml_with_date) do
      <<~XML
        <bibitem id="ISO123">
          <title>Test</title>
          <date type="published"><on>2019-06-15</on></date>
        </bibitem>
      XML
    end

    let(:xml_year_only) do
      <<~XML
        <bibitem id="ISO123">
          <title>Test</title>
          <date type="published"><on>2019</on></date>
        </bibitem>
      XML
    end

    let(:xml_year_month) do
      <<~XML
        <bibitem id="ISO123">
          <title>Test</title>
          <date type="published"><on>2019-06</on></date>
        </bibitem>
      XML
    end

    let(:xml_no_date) do
      <<~XML
        <bibitem id="ISO123">
          <title>Test</title>
        </bibitem>
      XML
    end

    it "returns true when date is within range" do
      result = subject.send(
        :pub_date_in_range?, xml_with_date,
        publication_date_after: "2019-01-01",
        publication_date_before: "2020-01-01"
      )
      expect(result).to be true
    end

    it "returns false when date is before :publication_date_after" do
      result = subject.send(
        :pub_date_in_range?, xml_with_date,
        publication_date_after: "2020-01-01"
      )
      expect(result).to be false
    end

    it "returns false when date is on or after " \
       ":publication_date_before (exclusive)" do
      result = subject.send(
        :pub_date_in_range?, xml_with_date,
        publication_date_before: "2019-06-15"
      )
      expect(result).to be false
    end

    it "returns true when date equals :publication_date_after (inclusive)" do
      result = subject.send(
        :pub_date_in_range?, xml_with_date,
        publication_date_after: "2019-06-15"
      )
      expect(result).to be true
    end

    it "handles year-only dates" do
      result = subject.send(
        :pub_date_in_range?, xml_year_only,
        publication_date_after: "2018-01-01",
        publication_date_before: "2020-01-01"
      )
      expect(result).to be true
    end

    it "handles year-month dates" do
      result = subject.send(
        :pub_date_in_range?, xml_year_month,
        publication_date_after: "2019-05-01",
        publication_date_before: "2019-07-01"
      )
      expect(result).to be true
    end

    it "returns false when no published date exists" do
      result = subject.send(:pub_date_in_range?, xml_no_date,
                            publication_date_after: "2019-01-01")
      expect(result).to be false
    end

    it "returns true with only :publication_date_after when date matches" do
      result = subject.send(:pub_date_in_range?, xml_with_date,
                            publication_date_after: "2019-01-01")
      expect(result).to be true
    end

    it "returns true with only :publication_date_before when date matches" do
      result = subject.send(:pub_date_in_range?, xml_with_date,
                            publication_date_before: "2020-01-01")
      expect(result).to be true
    end

    it "accepts YYYY and YYYY-MM bounds" do
      expect(subject.send(:pub_date_in_range?, xml_with_date,
                          publication_date_after: "2019",
                          publication_date_before: "2019-07")).to be true
      expect(subject.send(:pub_date_in_range?, xml_with_date,
                          publication_date_after: "2019-07")).to be false
    end
  end

  context "#std_id" do
    it "keeps the publication date range out of the key" do
      id, code = subject.send(
        :std_id, "ISO 19115-1", nil,
        { publication_date_after: "2018-01-01",
          publication_date_before: "2020-12-31" },
        :relaton_iso
      )
      expect(id).to eq "ISO(ISO 19115-1)"
      expect(code).to eq "ISO 19115-1"
    end

    it "combines with year and all_parts" do
      id, = subject.send(
        :std_id, "ISO 19115-1", "2014",
        { all_parts: true, publication_date_after: "2014-01-01" },
        :relaton_iso
      )
      expect(id).to eq "ISO(ISO 19115-1:2014 (all parts))"
    end
  end

  context "#check_bibliocache with date options" do
    let(:db) { Relaton::Db.new "testcache", nil }

    before(:each) do
      db.save_entry "ISO(ISO 123)", <<~XML
        <bibitem id="ISO123">
          <fetched>#{Date.today}</fetched>
          <title>Test</title>
          <date type="published"><on>2019-06-15</on></date>
        </bibitem>
      XML
    end

    after(:each) { db.clear }

    # A bare seeded entry cannot answer a ranged query: whether a newer
    # edition exists is knowable only from the flavor, so the range needs
    # its own qualified entry (metanorma#659).
    it "does not answer a ranged query from a bare seeded entry" do
      item = db.send(
        :check_bibliocache, "ISO 123", nil,
        { publication_date_after: "2019-01-01",
          fetch_db: true }, :relaton_iso
      )
      expect(item).to be_nil
    end

    it "answers a ranged query from its qualified entry over fetch_db" do
      opts = { publication_date_after: "2019-01-01" }
      key = db.send(:query_and_key, "ISO 123", nil, opts, :relaton_iso, nil)[1]
      db.save_entry "#{key}@range:after=2019-01-01", <<~XML
        <bibitem id="ISO123">
          <fetched>#{Date.today}</fetched>
          <title>Test</title>
          <date type="published"><on>2019-06-15</on></date>
        </bibitem>
      XML
      item = db.send(
        :check_bibliocache, "ISO 123", nil,
        { publication_date_after: "2019-01-01",
          fetch_db: true }, :relaton_iso
      )
      expect(item).to be_instance_of(Relaton::Iso::ItemData)
    end

    it "does not return base cached entry when date does not match" do
      item = db.send(
        :check_bibliocache, "ISO 123", nil,
        { publication_date_after: "2020-01-01",
          fetch_db: true }, :relaton_iso
      )
      expect(item).to be_nil
    end
  end

  context "class methods" do
    it "::init_bib_caches" do
      expect(FileUtils).to receive(:rm_rf).with(/\/\.relaton\/cache$/)
      expect(FileUtils).to receive(:rm_rf).with(/testcache\/cache$/)
      expect(Relaton::Db).to receive(:new).with(/\/\.relaton\/cache$/,
                                                /testcache\/cache$/)
      Relaton::Db.init_bib_caches(global_cache: true, local_cache: "testcache",
                                  flush_caches: true)
    end
  end

  context "modifing database" do
    let(:db) { Relaton::Db.new "testcache", "testcache2" }

    before(:each) do
      db.save_entry "ISO(ISO 123)", "<bibitem id='ISO123></bibitem>"
    end

    context "move to new dir" do
      let(:db) { Relaton::Db.new "global_cache", "local_cache" }

      after(:each) do
        FileUtils.rm_rf "global_cache"
        FileUtils.rm_rf "local_cache"
      end

      it "global cache" do
        expect(File.exist?("global_cache")).to be true
        expect(db.mv("testcache")).to eq "testcache"
        expect(File.exist?("testcache")).to be true
        expect(File.exist?("global_cache")).to be false
      end

      it "local cache" do
        expect(File.exist?("local_cache")).to be true
        expect(db.mv("testcache2", type: :local)).to eq "testcache2"
        expect(File.exist?("testcache2")).to be true
        expect(File.exist?("local_cache")).to be false
      end
    end

    it "warn if moving in existed dir" do
      expect(File).to receive(:exist?).with("new_cache_dir").and_return true
      allow(File).to receive(:exist?).and_call_original
      expect do
        expect(db.mv("new_cache_dir")).to be_nil
      end.to output(
        /\[relaton-db\] INFO: target directory exists/,
      ).to_stderr_from_any_process
    end

    it "clear" do
      expect(Relaton::Db::Cache.new("testcache").all).to be_any
      expect(Relaton::Db::Cache.new("testcache2").all).to be_any
      db.clear
      expect(Relaton::Db::Cache.new("testcache").all).to be_empty
      expect(Relaton::Db::Cache.new("testcache2").all).to be_empty
    end
  end

  context "query in local DB" do
    let(:db) { Relaton::Db.new "testcache", "testcache2" }

    before(:each) do
      db.save_entry "ISO(ISO 123)", <<~DOC
        <bibitem id='ISO123'>
          <title>The first test</title><edition>2</edition><date type="published"><on>2011-10-12</on></date>
        </bibitem>
      DOC
      db.save_entry "IEC(IEC 123)", <<~DOC
        <bibitem id="IEC123">
          <title>The second test</title><edition>1</edition><date type="published"><on>2015-12</on></date>
        </bibitem>
      DOC
    end

    after(:each) { db.clear }

    it "one document" do
      expect { db.fetch_db "ISO((ISO 124)" }
        .to raise_error Relaton::UnknownReferenceError
      item = db.fetch_db "ISO(ISO 123)"
      expect(item).to be_instance_of Relaton::Iso::ItemData
    end

    it "all documents" do
      items = db.fetch_all
      expect(items.size).to be 2
      expect(items[0]).to be_instance_of Relaton::Iec::ItemData
      expect(items[1]).to be_instance_of Relaton::Iso::ItemData
    end

    context "search for text" do
      it do
        items = db.fetch_all "test"
        expect(items.size).to eq 2
        items = db.fetch_all "first"
        expect(items.size).to eq 1
        expect(items[0].id).to eq "ISO123"
      end

      it "with spaces in text" do
        items = db.fetch_all "first test"
        expect(items.size).to eq 1
        expect(items[0].id).to eq "ISO123"
      end

      it "in attributes" do
        items = db.fetch_all "123"
        expect(items.size).to eq 2
        items = db.fetch_all "ISO"
        expect(items.size).to eq 1
        expect(items[0].id).to eq "ISO123"
      end

      it "and fail" do
        items = db.fetch_all "bibitem"
        expect(items.size).to eq 0
      end

      it "and edition" do
        items = db.fetch_all "123", edition: "2"
        expect(items.size).to eq 1
        expect(items[0].id).to eq "ISO123"
      end

      it "and year" do
        items = db.fetch_all "123", year: 2015
        expect(items.size).to eq 1
        expect(items[0].id).to eq "IEC123"
      end
    end
  end

  it "returns docid type" do
    db = Relaton::Db.new "testcache", "testcache2"
    expect(db.docid_type("CN(GB/T 1.1)")).to eq ["Chinese Standard", "GB/T 1.1"]
  end

  context "#fetch" do
    it "doesn't use cache" do
      docid = Relaton::Bib::Docidentifier.new content: "ISO 19115-1",
                                              type: "ISO"
      item = Relaton::Iso::ItemData.new docid: [docid]
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .with(pubid_of("ISO 19115-1"), nil, {}).and_return item
      bib = subject.fetch("ISO 19115-1", nil, {})
      expect(bib).to be_instance_of Relaton::Iso::ItemData
    end

    it "when no local db" do
      docid = Relaton::Bib::Docidentifier.new(content: "ISO 19115-1",
                                              type: "ISO")
      item = Relaton::Iso::ItemData.new(docidentifier: [docid],
                                        fetched: Date.today.to_s)
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .with(pubid_of("ISO 19115-1"), nil, {}).and_return item
      db = Relaton::Db.new "testcache", nil
      bib = db.fetch("ISO 19115-1", nil, {})
      expect(bib).to be_instance_of Relaton::Iso::ItemData
    end

    it "document with net retries" do
      registry = subject.instance_variable_get(:@registry)
      expect(registry.processors[:relaton_ietf]).to receive(:get)
        .and_raise(Relaton::RequestError).exactly(3).times
      expect do
        subject.fetch "RFC 8341", nil, retries: 3
      end.to raise_error Relaton::RequestError
    end

    it "strip reference" do
      expect(subject).to receive(:combine_doc)
        .with("ISO 19115-1", nil, {}, :relaton_iso)
        .and_return :doc
      expect(subject.fetch(" ISO 19115-1 ", nil, {})).to be :doc
    end

    # Routing check: a bare `CIPM ...` reference carries no `BIPM` prefix, so
    # this asserts the registry still resolves it to the BIPM processor and that
    # `#fetch` hands back the flavor's own item. The flavor's retrieval (index
    # lookup, document fetch) belongs to spec/bipm, so `Bibliography.get` is
    # stubbed — no cassette, no index download.
    it "BIPM Meeting" do
      docid = Relaton::Bib::Docidentifier.new(
        content: "CIPM 43rd Meeting (1950)", type: "BIPM",
      )
      item = Relaton::Bipm::ItemData.new docidentifier: [docid]
      expect(Relaton::Bipm::Bibliography).to receive(:get)
        .with(pubid_of("CIPM 43rd Meeting"), nil, {}).and_return item
      bib = subject.fetch("CIPM Meeting 43")
      expect(bib).to be_instance_of Relaton::Bipm::ItemData
      expect(bib.docidentifier.first.content).to eq "CIPM 43rd Meeting (1950)"
    end

    # Routing check: `#fetch` must hand an `IALA ...` reference to the IALA
    # processor. The flavor's retrieval belongs to spec/iala, so
    # `Bibliography.get` is stubbed.
    it "IALA" do
      docid = Relaton::Bib::Docidentifier.new(
        content: "IALA S1070 Ed 2.0", type: "IALA",
      )
      item = Relaton::Iala::ItemData.new docidentifier: [docid]
      expect(Relaton::Iala::Bibliography).to receive(:get)
        .with(pubid_of("IALA S1070"), nil, {}).and_return item
      bib = subject.fetch("IALA S1070")
      expect(bib).to be_instance_of Relaton::Iala::ItemData
      expect(bib.docidentifier.first.content).to eq "IALA S1070 Ed 2.0"
    end

    # Routing check for SAE; the flavor's retrieval belongs to spec/sae.
    it "SAE" do
      docid = Relaton::Bib::Docidentifier.new(
        content: "SAE J3016_202104", type: "SAE", primary: true,
      )
      item = Relaton::Sae::ItemData.new docidentifier: [docid]
      expect(Relaton::Sae::Bibliography).to receive(:get)
        .with(pubid_of("SAE J3016:2021"), nil, {}).and_return item
      bib = subject.fetch("SAE J3016:2021")
      expect(bib).to be_instance_of Relaton::Sae::ItemData
      expect(bib.docidentifier.first.content).to eq "SAE J3016_202104"
    end
  end

  it "fetch std" do
    docid = Relaton::Bib::Docidentifier.new(content: "ISO 19115-1", type: "ISO")
    item = Relaton::Iso::ItemData.new(docidentifier: [docid],
                                      fetched: Date.today.to_s)
    expect(Relaton::Iso::Bibliography).to receive(:get)
      .with(pubid_of("ISO 19115-1"), nil, {}).and_return item
    db = Relaton::Db.new "testcache", nil
    bib = db.fetch_std("ISO 19115-1", nil, :relaton_iso, {})
    expect(bib).to be_instance_of Relaton::Iso::ItemData
  end

  it "fetch std with the flavor the caller names" do
    expect(Relaton::Iso::Bibliography).not_to receive(:get)
    expect(Relaton::Iec::Bibliography).to receive(:get)
      .with(pubid_of("ISO 19115-1"), nil, {}).and_return nil
    Relaton::Db.new(nil, nil).fetch_std("ISO 19115-1", nil, :relaton_iec, {})
  end

  context "async fetch" do
    let(:queue) { Queue.new }

    it "success" do
      refs = ["ITU-T G.993.5", "ITU-T G.994.1", "ITU-T H.264.1", "ITU-T H.740",
              "ITU-T Y.1911", "ITU-T Y.2012", "ITU-T Y.2206", "ITU-T O.172",
              "ITU-T G.780/Y.1351", "ITU-T G.711", "ITU-T G.1011"]
      results = []
      refs.each do |ref|
        expect(subject).to receive(:fetch).with(ref, nil, {}).and_return :result
        subject.fetch_async(ref) { |r| queue << [r, ref] }
      end
      Timeout.timeout(60) { refs.size.times { results << queue.pop } }
      results.each do |result|
        expect(result[0]).to be :result
      end
    end

    it "BIPM i18n" do
      refs = ["CGPM -- Resolution (1889)", "CGPM -- Résolution (1889)",
              "CGPM -- Réunion 9 (1948)", "CGPM -- Meeting 9 (1948)"]
      results = []
      refs.each do |ref|
        expect(subject).to receive(:fetch).with(ref, nil, {}).and_return :result
        subject.fetch_async(ref) { |r| queue << [r, ref] }
      end
      Timeout.timeout(60) { refs.size.times { results << queue.pop } }
      results.each do |result|
        expect(result[0]).to be :result
      end
    end

    it "prefix not found", vcr: "rfc_unsuccess" do
      result = ""
      subject.fetch_async("ABC 123456") { |r| queue << r }
      Timeout.timeout(5) { result = queue.pop }
      expect(result).to be_nil
    end

    it "handle HTTP request error" do
      expect(subject).to receive(:fetch).and_raise Relaton::RequestError
      subject.fetch_async("ISO REF") { |r| queue << r }
      result = Timeout.timeout(5) { queue.pop }
      expect(result).to be_instance_of Relaton::RequestError
    end

    it "handle other errors" do
      expect(subject).to receive(:fetch).and_raise Errno::EACCES
      log_io = Relaton.logger_pool[:default].instance_variable_get(:@logdev)
      expect(log_io).to receive(:write).with(
        "[relaton-db] ERROR: `ISO REF` -- Permission denied\n",
      )
      subject.fetch_async("ISO REF") { |r| queue << r }
      result = Timeout.timeout(5) { queue.pop }
      expect(result).to be_nil
    end

    # relaton#412: a prose-ish docid no grammar can read ("ISO Standards
    # Tag Set" in a vocabulary corpus) is a not-found input, not a failure.
    it "degrades an unreadable reference to not-found (relaton#412)" do
      unreadable = Class.new(StandardError) { include Pubid::Errors::Error }
      expect(subject).to receive(:fetch)
        .and_raise unreadable, "Failed to match: expected one of ['ISO']"
      log_io = Relaton.logger_pool[:default].instance_variable_get(:@logdev)
      expect(log_io).to receive(:write).with(
        "[relaton-db] INFO: `ISO Standards Tag Set` -- " \
        "Failed to match: expected one of ['ISO']\n",
      )
      subject.fetch_async("ISO Standards Tag Set") { |r| queue << r }
      result = Timeout.timeout(5) { queue.pop }
      expect(result).to be_nil
    end

    # metanorma-standoc CI deadlock, 2026-11-13: pubid 2.0.23 made
    # "NIST 123" parseable, the flavor `get` mock mismatched, and the
    # RSpec::Mocks::MockExpectationError -- an Exception, not a
    # StandardError -- killed the worker thread; the consumer then
    # blocked forever on the missing completion.
    it "delivers the completion when a non-StandardError escapes fetch" do
      expect(subject).to receive(:fetch)
        .and_raise RSpec::Mocks::MockExpectationError.new("mock mismatch")
      subject.fetch_async("ISO REF") { |r| queue << r }
      result = Timeout.timeout(5) { queue.pop }
      expect(result).to be_nil
    end

    it "keeps the worker serving after a non-StandardError escape" do
      expect(subject).to receive(:fetch).once.ordered
        .and_raise RSpec::Mocks::MockExpectationError.new("mock mismatch")
      expect(subject).to receive(:fetch).once.ordered.and_return(:ok)
      subject.fetch_async("ISO REF") { |r| queue << [:first, r] }
      subject.fetch_async("ISO REF") { |r| queue << [:second, r] }
      Timeout.timeout(5) do
        expect([queue.pop, queue.pop])
          .to contain_exactly([:first, nil], [:second, :ok])
      end
    end

    it "use threads number from RELATON_FETCH_PARALLEL" do
      expect(ENV).to receive(:[]).with("RELATON_FETCH_PARALLEL").and_return(1)
      allow(ENV).to receive(:[]).and_call_original
      expect(Relaton::Db::WorkersPool).to receive(:new).with(1).and_call_original
      expect(subject).to receive(:fetch).with("ITU-T G.993.5", nil, {})
      subject.fetch_async("ITU-T G.993.5") { |r| queue << r }
      Timeout.timeout(50) { queue.pop }
    end
  end

  context "#fetch parse-first routing (relaton#205)" do
    # The calls of pubid's grammar parse while the block runs. The flavors
    # parse through the baked PARG artifact, so count the artifact's engine
    # entry: flavors on the bound-map path (typed model bindings) enter
    # through #parse_and_bind, the tree-path flavors through #parse.
    def grammar_parses
      count = 0
      trace = TracePoint.new(:call) do |tp|
        count += 1 if tp.defined_class == Pubid::Parg::Artifact &&
          %i[parse parse_and_bind].include?(tp.method_id)
      end
      trace.enable { yield }
      count
    end

    it "routes by the parsed pubid class and keys the cache with that parse" do
      expect(Pubid).to receive(:parse).with("ISO 8601-1:2021").once.and_call_original
      expect(Relaton::Db::Registry.instance[:relaton_iso])
        .not_to receive(:cache_pubid)
      expect(Relaton::Iso::Bibliography).to receive(:get).with(
        pubid_of("ISO 8601-1:2021"), anything, anything
      ).and_return(nil)
      subject.fetch("ISO 8601-1:2021")
    end

    it "parses the reference once and hands that parse to the flavor's get" do
      got = nil
      allow(Relaton::Iso::Bibliography).to receive(:get) do |ref, *|
        got = ref
        nil
      end
      db = Relaton::Db.new "testcache", nil
      expect(grammar_parses { db.fetch("ISO 19115-1", "2014") }).to eq 1
      expect(got).to be_a Pubid::Iso::Identifier
      # unfolded: the year goes to get as its own argument, not into the pubid
      expect(got.to_s).to eq "ISO 19115-1"
    end

    it "routes a co-published identifier to the flavor its printed form names first" do
      calls = []
      expect(Relaton::Iso::Bibliography).to receive(:get) do |ref, *|
        calls << :iso
        expect(ref).to be_a Pubid::Iso::Identifier
        expect(ref.to_s).to eq "ISO/IEC 27001:2022"
        nil
      end
      # IEC is asked only after ISO misses (the co-publisher fall-through).
      allow(Relaton::Iec::Bibliography).to receive(:get) { calls << :iec && nil }
      subject.fetch("ISO/IEC 27001:2022")
      expect(calls).to eq %i[iso iec]
    end

    it "hands get the String when the flavor gives no pubid" do
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with("IEV", anything, anything).and_return(nil)
      subject.fetch "IEV"
    end

    # CEI is IEC's French spelling: pubid-iec normalizes it to IEC on parse,
    # so it is never the flavor's own exact parse — the prefix routes it and
    # the String reaches the flavor's own pubid (relaton#243).
    it "routes the French CEI spelling to the IEC flavor" do
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(kind_of(Pubid::Iec::Identifier), anything, anything).and_return(nil)
      subject.fetch "CEI 62303:2008"
    end

    it "raises for a DOI-shaped string no flavor claims" do
      expect(Relaton::Un::Bibliography).not_to receive(:get)
      expect { subject.fetch("10.17487/RFC3986") }
        .to raise_error Relaton::UnknownReferenceError
    end

    it "hands an IEC reference with many colons to IEC unchanged" do
      ref = "IEC 60034-1:1969+AMD1:1977+AMD2:1979+AMD3:1980 CSV"
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(pubid_of(ref), anything, anything).and_return(nil)
      subject.fetch ref
    end

    it "raises for a reference no flavor recognizes" do
      expect { subject.fetch("ABC 123456") }
        .to raise_error Relaton::UnknownReferenceError, /ABC 123456/
    end
  end

  # relaton#205 PR 3: a co-published document that the lead flavor's catalog
  # does not have is asked of its co-publishers' flavors, in the order the
  # parsed pubid holds them (pubid#469, #472).
  context "#fetch co-publisher fall-through (relaton#205)" do
    let(:iec_item) do
      Relaton::Iec::ItemData.new(
        docidentifier: [Relaton::Bib::Docidentifier.new(content: "ISO/IEC 27001:2022", type: "IEC")],
      )
    end

    # Db hands back the item through its XML, so not the same object.
    matcher :be_iec_item do
      match do |actual|
        actual.is_a?(Relaton::Iec::ItemData) &&
          actual.docidentifier.first.content == "ISO/IEC 27001:2022"
      end
    end

    it "asks the co-publisher's flavor when the lead has no record" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(pubid_of("ISO/IEC 27001:2022"), nil, {}).and_return(iec_item)
      expect do
        expect(subject.fetch("ISO/IEC 27001:2022")).to be_iec_item
      end.to output(/\(ISO\/IEC 27001:2022\) Not found; trying co-publisher `IEC`/)
        .to_stderr_from_any_process
    end

    it "gives the co-publisher its own parse of the reference" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get) do |ref, *|
        expect(ref).to be_a Pubid::Iec::Identifier
        nil
      end
      subject.fetch("ISO/IEC 27001:2022")
    end

    it "asks the co-publishers in the order the pubid holds them" do
      calls = []
      { Iso: nil, Iec: nil, Ieee: :item }.each do |flavor, answer|
        allow(Relaton.const_get(flavor)::Bibliography).to receive(:get) do
          calls << flavor
          answer && iec_item
        end
      end
      # The IEEE flavor reads the item back with its own class.
      expect(subject.fetch("ISO/IEC/IEEE 15288")).to be_a Relaton::Ieee::ItemData
      expect(calls).to eq %i[Iso Iec Ieee]
    end

    it "does not ask a co-publisher when the lead has the record" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(iec_item)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      subject.fetch("ISO/IEC 27001:2022")
    end

    it "asks nobody else for a reference with no co-publisher" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      expect(subject.fetch("ISO 8601")).to be_nil
    end

    it "skips a co-publisher whose flavor cannot parse the lead's form" do
      expect(Relaton::Ieee::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      expect do
        expect(subject.fetch("IEEE/ISO 11073-10101")).to be_nil
      end.to output(/co-publisher `ISO` cannot read it/).to_stderr_from_any_process
    end

    # HL7 co-publishes ISO standards (ISO/HL7 21731) and no relaton flavor
    # serves it. ASTM was this example until pubid's astm grammar learned to
    # read the jointly published designations (ISO/ASTM 52900) — ASTM has a
    # flavor, so the reference now falls through to it instead.
    it "skips a co-publisher that has no flavor" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      expect(Relaton::Ieee::Bibliography).not_to receive(:get)
      expect(subject.fetch("ISO/HL7 21731")).to be_nil
    end

    it "skips a co-publisher whose flavor gives no pubid for the form" do
      allow(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      allow(Relaton::Iec::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Ieee::Bibliography).not_to receive(:get)
      expect(subject.fetch("ISO/IEC/IEEE 15288:2023/DAmd 1")).to be_nil
    end

    it "falls through from a PREFIX(...) wrapper with the unwrapped reference" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(pubid_of("ISO/IEC 27001:2022"), nil, {}).and_return(iec_item)
      expect(subject.fetch("ISO(ISO/IEC 27001:2022)")).to be_iec_item
    end

    it "falls through from a reference with an en dash" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(pubid_of("ISO/IEC 27001-1"), nil, {}).and_return(nil)
      expect(subject.fetch("ISO/IEC 27001–1")).to be_nil
    end

    it "lets a parse error from inside the co-publisher's get propagate" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .and_raise(Pubid::Errors::ParseError, "bad data")
      expect { subject.fetch("ISO/IEC 27001:2022") }
        .to raise_error Pubid::Errors::ParseError, /bad data/
    end

    it "does not fall through on a transport failure" do
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .and_raise(Relaton::RequestError, "timeout").at_least(:once)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      expect { subject.fetch("ISO/IEC 27001:2022") }
        .to raise_error Relaton::RequestError
    end

    it "answers a second fetch from the caches with no flavor call" do
      db = Relaton::Db.new "testcache", nil
      expect(Relaton::Iso::Bibliography).to receive(:get).once.and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get).once.and_return(iec_item)
      db.fetch("ISO/IEC 27001:2022")
      expect(db.fetch("ISO/IEC 27001:2022")).to be_iec_item
    end

    it "does not fall through from a flavor the caller names" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).not_to receive(:get)
      subject.fetch_std("ISO/IEC 27001:2022", nil, :relaton_iso)
    end

    it "falls through when fetch_std routes" do
      expect(Relaton::Iso::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iec::Bibliography).to receive(:get).and_return(iec_item)
      expect(subject.fetch_std("ISO/IEC 27001:2022")).to be_iec_item
    end
  end

  # relaton#45: ANSI owns its prefix by the parse. A curated record answers
  # when one exists; every other fetch falls through to the co-publishers'
  # flavors. A bare designation names no co-publisher, and IEEE is asked: its
  # catalogue holds the series it administers for ANSI.
  context "#fetch ANSI fall-through (relaton#45)" do
    let(:ieee_item) do
      Relaton::Ieee::ItemData.new(
        docidentifier: [Relaton::Bib::Docidentifier.new(content: "ANSI C63.4", type: "IEEE")],
      )
    end

    matcher :be_ieee_item do
      match do |actual|
        actual.is_a?(Relaton::Ieee::ItemData) &&
          actual.docidentifier.first.content == "ANSI C63.4"
      end
    end

    it "answers ANSI X9.62-2005 from the curated record" do
      item = subject.fetch("ANSI X9.62-2005")

      expect(item).to be_instance_of Relaton::Bib::ItemData
      expect(item.docidentifier.first.content).to eq "ANSI X9.62-2005"
      expect(item.title.first.content).to eq(
        "Public Key Cryptography for the Financial Services Industry, " \
        "The Elliptic Curve Digital Signature Algorithm (ECDSA)"
      )
    end

    it "routes a bare designation to ANSI, and asks IEEE for it" do
      expect(Relaton::Ansi::Bibliography).to receive(:get)
        .with(pubid_of("ANSI C63.4"), nil, {}).and_return(nil)
      expect(Relaton::Ieee::Bibliography).to receive(:get)
        .with(pubid_of("ANSI C63.4"), nil, {}).and_return(ieee_item)
      expect do
        expect(subject.fetch("ANSI C63.4")).to be_ieee_item
      end.to output(/\(ANSI C63.4\) Not found; trying co-publisher `IEEE`/)
        .to_stderr_from_any_process
    end

    it "asks the co-publisher the designation names" do
      expect(Relaton::Ansi::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Ieee::Bibliography).to receive(:get)
        .with(pubid_of("ANSI/IEEE 528"), nil, {}).and_return(ieee_item)
      expect(subject.fetch("ANSI/IEEE 528")).to be_ieee_item
    end

    it "asks the NISO co-publisher for an ANSI/NISO designation" do
      niso_item = Relaton::Niso::ItemData.new(
        docidentifier: [
          Relaton::Bib::Docidentifier.new(
            content: "ANSI/NISO Z39.88-2004 (R2010)", type: "ANSI/NISO",
          ),
        ],
      )
      expect(Relaton::Ansi::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Ieee::Bibliography).not_to receive(:get)
      expect(Relaton::Niso::Bibliography).to receive(:get)
        .with(pubid_of("ANSI/NISO Z39.88-2004"), nil, {})
        .and_return(niso_item)
      expect(subject.fetch("ANSI/NISO Z39.88-2004"))
        .to have_attributes(docidentifier: [have_attributes(
          content: "ANSI/NISO Z39.88-2004 (R2010)", type: "ANSI/NISO",
        )])
    end

    it "asks the NEMA co-publisher for an ANSI/NEMA designation" do
      nema_item = Relaton::Nema::ItemData.new(
        docidentifier: [
          Relaton::Bib::Docidentifier.new(
            content: "ANSI/NEMA C78.377-2017 (R2024)", type: "NEMA",
          ),
        ],
      )
      expect(Relaton::Ansi::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Nema::Bibliography).to receive(:get)
        .with(pubid_of("ANSI/NEMA C78.377-2017 (R2024)"), nil, {})
        .and_return(nema_item)
      expect(subject.fetch("ANSI/NEMA C78.377-2017 (R2024)"))
        .to have_attributes(docidentifier: [have_attributes(
          content: "ANSI/NEMA C78.377-2017 (R2024)", type: "NEMA",
        )])
    end

    it "skips a co-publisher whose flavor cannot parse the ANSI-led form" do
      expect(Relaton::Ansi::Bibliography).to receive(:get).and_return(nil)
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      expect(Relaton::Ieee::Bibliography).not_to receive(:get)
      expect do
        expect(subject.fetch("ANSI/ISO 9899:1990")).to be_nil
      end.to output(/co-publisher `ISO` cannot read it/).to_stderr_from_any_process
    end
  end

  context "#check_date_range cutoff determinism (metanorma#659)" do
    def dated_item(docid, date)
      Relaton::Bib::Bibitem.from_xml(
        <<~XML
          <bibitem id="#{docid.tr(' :', '--')}">
            <title>Edition #{date}</title>
            <docidentifier type="ISO" primary="true">#{docid}</docidentifier>
            <date type="published"><on>#{date}-01-01</on></date>
          </bibitem>
        XML
      )
    end

    def undated_item(published)
      Relaton::Bib::Bibitem.from_xml(
        <<~XML
          <bibitem id="ISO-10303-1">
            <title>Undated</title>
            <docidentifier type="ISO" primary="true">ISO 10303-1</docidentifier>
            <date type="published"><on>#{published}-01-01</on></date>
          </bibitem>
        XML
      )
    end

    let(:db) { Relaton::Db.new "testcache", nil }
    let(:fetches) { [] }

    before do
      allow(db).to receive(:net_retry) do |_code, _year, opts, *_rest|
        fetches << opts
        case
        when opts[:publication_date_before].nil? then dated_item("ISO 10303-1:2024", "2024")
        when opts[:publication_date_before] >= "2022" then dated_item("ISO 10303-1:2021", "2021")
        else dated_item("ISO 10303-1:1994", "1994")
        end
      end
    end

    it "answers each cutoff from its own fetch, not from the cache pool " \
       "earlier cutoffs populated" do
      old = db.fetch("ISO 10303-1", nil, publication_date_before: "2015-01-01")
      expect(old.docidentifier.first.content).to include("1994")

      # A later cutoff must not be answered from the pool the earlier
      # cutoff left behind: 2021 exists and is in range, so it must be
      # fetched and served.
      recent = db.fetch("ISO 10303-1", nil, publication_date_before: "2022-01-01")
      expect(recent.docidentifier.first.content).to include("2021")
    end

    it "serves a repeated identical cutoff from its qualified cache entry " \
       "without refetching" do
      db.fetch("ISO 10303-1", nil, publication_date_before: "2015-01-01")
      db.fetch("ISO 10303-1", nil, publication_date_before: "2015-01-01")
      expect(fetches.size).to eq 1
    end

    it "never lets a ranged answer overwrite the unqualified query row" do
      allow(db).to receive(:net_retry) do |_code, _year, opts, *_rest|
        fetches << opts
        if opts[:publication_date_before]
          # Undated answer: item_key == query key, must not write the row.
          undated_item("2021")
        else
          dated_item("ISO 10303-1:2024", "2024")
        end
      end

      ranged = db.fetch("ISO 10303-1", nil, publication_date_before: "2015-01-01")
      expect(ranged.docidentifier.first.content).not_to include(":")

      # The unqualified query must fetch its own (latest) answer rather
      # than serve the cutoff pick the ranged fetch produced.
      latest = db.fetch("ISO 10303-1")
      expect(latest.docidentifier.first.content).to include("2024")
      expect(fetches.size).to eq 2
    end
  end
end
