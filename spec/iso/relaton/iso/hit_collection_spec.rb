require "relaton/iso"

describe Relaton::Iso::HitCollection do
  # Materialise a row the way Relaton::Index does: serialise a parsed id to the
  # hash the index stores, then read it back via from_hash. The stored hash
  # carries `_type`, so from_hash rebuilds the concrete subclass — exactly as
  # production does. (A hand-built flat hash omits `_type` and only resolves to
  # a bare Identifier, whose `==` never matches a parsed id.)
  def index_id(ref)
    ::Pubid::Iso::Identifier.from_hash(::Pubid::Iso::Identifier.parse(ref).to_hash)
  end

  let(:hit1) { Relaton::Iso::Hit.new({ id: ::Pubid::Iso::Identifier.parse("ISO 19115-1:2014") }) }
  let(:hit2) { Relaton::Iso::Hit.new({ id: ::Pubid::Iso::Identifier.parse("ISO 19115-2:2015") }) }

  let(:ref) { ::Pubid::Iso::Identifier.parse "ISO 19115-1:2014" }
  subject { described_class.new ref }

  describe "#ref_pubid_no_year" do
    it "returns pubid without year" do
      expect(subject.ref_pubid_no_year.to_s).to eq "ISO 19115-1"
    end
  end

  describe "#ref_pubid_excluded" do
    it "returns pubid with excluded parts" do
      expect(subject.ref_pubid_excluded.to_s).to eq "ISO 19115-1"
    end
  end

  describe "#find" do
    # Production index rows are always deserialized into Pubid::Identifier by
    # Relaton::Index (via the `pubid_class`), so mirror that here. Two part-1
    # rows (one materialised via from_hash, one via parse) exercise that find
    # keeps every matching row when not querying all parts.
    let(:index) do
      idx = Relaton::Index::Type.new :iso
      idx.instance_variable_set :@index, [
        { id: index_id("ISO 19115-1:2014") },
        { id: index_id("ISO 19115-2:2015") },
        { id: index_id("ISO 19115-3:2016") },
        { id: ::Pubid::Iso::Identifier.parse("ISO 19115-1:2014") },
      ]
      idx
    end

    before { expect(subject).to receive(:index).and_return index }

    it "finds all rows matching the ref" do
      expect(subject.find).to be_a described_class
      expect(subject.size).to eq 2
      expect(subject.first).to be_a Relaton::Iso::Hit
    end

    it "fing all parts & reverse sort by pubid" do
      subject.instance_variable_set :@ref, ref.to_all_parts
      expect(subject.find.size).to eq 3
      expect(subject.first.pubid.to_s).to eq "ISO 19115-3:2016"
    end
  end

  describe "#pubid_match?" do
    it "exclude year" do
      expect(subject.pubid_match?(index_id("ISO 19115-1"))).to be true
    end

    it "exclude edition" do
      cand = index_id("ISO 19115-1:2014")
      cand.edition = ::Pubid::Components::Edition.new(number: "2")
      expect(subject.pubid_match?(cand)).to be true
    end
  end

  describe "#normalize_compound_part" do
    # The v1-generated index stores a compound part such as "5-1-3" whole in
    # the part string (subpart nil), the way Relaton::Index materialises rows.
    # A parsed query splits it, so the candidate must be re-split before
    # comparison. pubid holds ISO part and subpart as plain strings.
    it "splits a compound part value on the first dash" do
      cand = ::Pubid::Iso::Identifier.parse "ISO 19115"
      cand.part = "5-1-3"
      result = subject.normalize_compound_part cand
      expect(result.part).to eq "5"
      expect(result.subpart).to eq "1-3"
    end

    it "leaves a simple (dash-free) part unchanged" do
      cand = ::Pubid::Iso::Identifier.parse "ISO 19115-2"
      result = subject.normalize_compound_part cand
      expect(result.part).to eq "2"
      expect(result.subpart).to be_nil
    end

    it "leaves an already-split part (subpart present) unchanged" do
      cand = ::Pubid::Iso::Identifier.parse "ISO 19115"
      cand.part = "5-1"
      cand.subpart = "3"
      result = subject.normalize_compound_part cand
      expect(result.part).to eq "5-1"
      expect(result.subpart).to eq "3"
    end

    it "leaves an identifier without a part unchanged" do
      cand = ::Pubid::Iso::Identifier.parse "ISO 19115"
      result = subject.normalize_compound_part cand
      expect(result.part).to be_nil
      expect(result.subpart).to be_nil
    end
  end

  describe "#excludings" do
    it "returns excluded parts" do
      expect(subject.excludings).to eq %i[year stage iteration]
    end

    it "returns excluded parts with all_parts" do
      subject.instance_variable_set :@ref, ref.to_all_parts
      expect(subject.excludings).to eq %i[year part stage iteration]
    end

    it "returns excluded parts when ref has no part" do
      subject.instance_variable_set :@ref, ::Pubid::Iso::Identifier.parse("ISO 19115")
      expect(subject.excludings).to eq %i[year part stage iteration]
    end
  end

  it "#index" do
    expect(subject.index).to be_a Relaton::Index::Type
  end

  describe "#fetch_doc" do
    it "no all_parts" do
      subject.instance_variable_set :@array, [hit1, hit2]
      expect(hit1).to receive(:item).and_return :doc
      expect(subject.fetch_doc).to be :doc
    end

    it "all_parts" do
      subject.instance_variable_set :@ref, ref.to_all_parts
      subject.instance_variable_set :@array, [hit1, hit2]
      expect(subject).to receive(:to_all_parts).and_return :doc
      expect(subject.fetch_doc).to be :doc
    end

    it "all_parts with size 1" do
      subject.instance_variable_set :@array, [hit1]
      expect(hit1).to receive(:item).and_return :doc
      expect(subject.fetch_doc).to be :doc
    end
  end

  describe "#to_all_parts" do
    let(:hit_no_part) do
      Relaton::Iso::Hit.new({ id: ::Pubid::Iso::Identifier.parse("ISO 19115:2014") })
    end

    let(:docid) { Relaton::Iso::Docidentifier.new(content: hit1.pubid) }
    let(:relation_doc) { Relaton::Iso::ItemData.new(docidentifier: [docid]) }

    it "fetch first doc when no part" do
      subject.instance_variable_set :@array, [hit_no_part]
      expect(hit_no_part).to receive(:item).and_return :doc
      expect(subject.to_all_parts).to be :doc
    end

    it "fetch all parts" do
      subject.instance_variable_set :@array, [hit1, hit2]
      expect(hit1).to receive(:item).and_return relation_doc
      all_parts_item = subject.to_all_parts
      expect(all_parts_item).to be_a Relaton::Iso::ItemData
      expect(all_parts_item.relation.size).to eq 2
      expect(all_parts_item.relation[0]).to be_a Relaton::Iso::Relation
      expect(all_parts_item.relation[0].bibitem).to be_a Relaton::Iso::ItemData
      expect(all_parts_item.relation[0].bibitem.docidentifier.size).to eq 1
      expect(all_parts_item.relation[0].bibitem.docidentifier[0].to_s).to eq "ISO 19115-1:2014"
      expect(all_parts_item.relation[1].bibitem.docidentifier[0].to_s).to eq "ISO 19115-2:2015"
    end

    # metanorma/suma#216: an undated all-parts citation built its entry
    # from the lowest-part record and inherited that record's withdrawn
    # status and edition date - rendering a withdrawal note for a live
    # series. The series entry must carry neither.
    it "drops the base record's edition status and dates" do
      base = Relaton::Iso::ItemData.new(docidentifier: [docid])
      base.status = Relaton::Bib::Status.new(
        stage: Relaton::Bib::Status::Stage.new(content: "95.99"),
      )
      base.date = [Relaton::Bib::Date.new(type: "published", on: "1997")]
      subject.instance_variable_set :@array, [hit1, hit2]
      expect(hit1).to receive(:item).and_return base

      all_parts_item = subject.to_all_parts

      aggregate_failures do
        expect(all_parts_item.status).to be_nil
        expect(all_parts_item.date).to be_empty
        expect(all_parts_item.relation.size).to eq 2
      end
    end
  end
end
