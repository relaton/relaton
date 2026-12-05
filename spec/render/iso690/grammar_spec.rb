# frozen_string_literal: true

require_relative "../spec_helper"

# The clause 8 grammar is the charter both directions work over: the
# style packs place its elements, and the parser reads them back in it.
RSpec.describe Relaton::Render::Iso690::Grammar do
  def norm(slot)
    slot.to_s.delete("_").downcase.to_sym
  end

  def template_slots(template)
    template.to_s.scan(Relaton::Render::Iso690::Template::SLOT).flatten
      .map { |slot| norm(slot) }
  end

  def style_files
    Dir[File.join(__dir__, "../../../lib/relaton/render/iso690/styles/*.yml")]
  end

  it "classifies every wire type the engine maps into a grammar kind" do
    kinds = Relaton::Render::Iso690::Kinds::TO_KIND.values.uniq
    # online stands for the types whose kinds land with #658
    expect(kinds - described_class.kinds - %w[online]).to be_empty
  end

  it "keeps every grammar slot in the engine's element vocabulary" do
    slots = described_class.kinds.flat_map { |kind| described_class.slots(kind) }
      .uniq
    expect(slots - Relaton::Render::Iso690::Fields::ELEMENT_SLOTS).to be_empty
  end

  it "names each kind's clause and table" do
    expect(described_class.clause_of("monograph")).to eq "8.2"
    expect(described_class.clause_of("component_part")).to eq "8.3"
    expect(described_class.clause_of("continuing")).to eq "8.4"
    expect(described_class.clause_of("serial_part")).to eq "8.4"
    expect(described_class.clause_of("patent")).to eq "8.10"
    expect(described_class.clause_of("report")).to eq "8.11"
    expect(described_class.clause_of("standard")).to eq "8.11"
    expect(described_class.clause_of("webdoc")).to eq "8.14"
    expect(described_class.title_of("standard")).to match(/Standards/)
  end

  it "lists the tables' elements in clause 8 order" do
    expect(described_class.slots("monograph")).to eq(
      %i[creator title medium edition series production date updated
         identifier location access],
    )
    expect(described_class.slots("component_part")).to eq(
      %i[creator title component_part medium edition series production date
         extent updated identifier location access],
    )
    expect(described_class.slots("serial_part")).to eq(
      %i[creator title component_part medium edition production date extent
         identifier location access],
    )
    expect(described_class.slots("webdoc")).to eq(
      %i[creator title component_part edition production date updated
         identifier location access],
    )
  end

  it "marks each table's required elements" do
    expect(described_class.required_slots("monograph"))
      .to eq %i[creator title production date]
    expect(described_class.required_slots("component_part"))
      .to eq %i[creator title component_part production date extent]
    expect(described_class.required_slots("standard"))
      .to eq %i[creator title date]
  end

  # Every ISO 690 pack keeps each kind's elements in the table's order;
  # a pack of another family (APA, Chicago, LNCS…) orders by its own
  # convention and is not checked against the ISO tables
  it "keeps the ISO 690 packs' per-kind templates in clause 8 order" do
    style_files.each do |path|
      style = Relaton::Render::Iso690::Style.load(path)
      next unless style.family.to_s == "iso690" || style.family.to_s.empty?

      style.per_type.each do |variant|
        # perType variants are keyed by kind (the ISO 690 packs) or by
        # wire type (a family's own taxonomy)
        kind = if described_class.kinds.include?(variant.type.to_s)
                 variant.type.to_s
               else
                 style.kind_for(variant.type)
               end
        next unless described_class.kinds.include?(kind)

        order = described_class.slots(kind).map { |slot| norm(slot) }
        used = template_slots(variant.template).select { |s| order.include?(s) }
        indices = used.map { |slot| order.index(slot) }
        expect(indices).to eq(indices.sort),
          "#{File.basename(path)} #{variant.type} (#{kind}): " \
          "#{used.inspect} is not in the table order #{order.inspect}"
      end
    end
  end

  # The default pack renders every required element its kind models
  it "carries every required element in the default pack's templates" do
    style = Relaton::Render::Iso690::Style.load("author-date")
    described_class.kinds.each do |kind|
      next if %w[program cartographic audiovisual graphic music archival
                 dataset social unpublished].include?(kind)

      template = style.template_for(kind)
      used = template_slots(template)
      required = described_class.required_slots(kind).map { |slot| norm(slot) }
      expect(required - used).to be_empty,
        "#{kind}: required #{required.inspect} missing from #{template.inspect}"
    end
  end
end
