# frozen_string_literal: true

require "relaton/core/moxml_document_order"

RSpec.describe Relaton::Core::MoxmlDocumentOrder do
  it "returns the document as the root element's parent" do
    root = Moxml.new(:leptris).parse("<root/>").root
    parent = root.at("..")

    expect(parent).not_to equal(root)
    expect(parent).to be_a(Moxml::Document)
  end

  it "returns the parent element for a child node" do
    root = Moxml.new(:leptris).parse("<root><child/></root>").root

    expect(root.at_xpath("child").at("..")).to equal(root)
  end
end
