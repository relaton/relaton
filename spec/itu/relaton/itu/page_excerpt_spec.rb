require "timeout"
require "relaton/itu/page_excerpt"

describe Relaton::Itu::PageExcerpt do
  it "keeps the text around comments, scripts and styles" do
    page = "Traffic<!-- a --> refused<script>var b;</script > " \
           "Ref:<STYLE>c</style> 42"

    expect(described_class.of(page)).to eq "Traffic refused Ref: 42"
  end

  it "drops a comment that the page does not close" do
    expect(described_class.of("<p>Refused</p><!-- cut")).to eq "Refused"
  end

  it "drops a script that the page does not close" do
    expect(described_class.of("<p>Refused</p><script>var a")).to eq "Refused"
  end

  ["<!--", "<script>", "<script></script "].each do |markup|
    it "reads a large page of repeated #{markup.inspect} in linear time" do
      page = markup * (400_000 / markup.size)

      expect { Timeout.timeout(5) { described_class.of(page) } }
        .not_to raise_error
    end
  end
end
