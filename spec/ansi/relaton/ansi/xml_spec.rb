# frozen_string_literal: true

require "relaton/ansi"

# Validates the curated ANSI records against the grammar
# (relaton#1028): the flavour has no model of its own, its records are plain
# Bib::ItemData serialized through the shared biblio grammar.
RSpec.describe "Relaton::Ansi XML schema" do
  let(:schema) { Relaxng.new "../../grammar/biblio-compile.rng" }

  it "validates the curated records against the grammar" do
    records = Relaton::Ansi::Bibliography.records
    expect(records).not_to be_empty
    records.each do |item|
      expect(schema.validate(item.to_xml(bibdata: true))).to eq []
    end
  end
end
