RSpec.describe Relaton::CommonProfile::Manifest do
  let(:dir) do
    @dir ||= begin
      tmp = Dir.mktmpdir
      %w[iso ietf].each { |name| Dir.mkdir(File.join(tmp, name)) }
      write(tmp, "iso", "main",
            "@id" => "https://relaton.org/orgs/iso",
            "relaton:sources" => [
              { "feed" => "iso-website", "at" => "2026-12-05" },
            ])
      write(tmp, "iso", "45432",
            "@id" => "https://relaton.org/units/iso/45432",
            "relaton:sources" => [
              { "feed" => "iso-open-data", "at" => "2026-12-06T04:38:51Z" },
            ])
      write(tmp, "ietf", "quic",
            "@id" => "https://relaton.org/units/ietf/quic",
            "relaton:sources" => [
              { "feed" => "datatracker", "at" => "2026-12-06T04:39:07Z" },
            ])
      tmp
    end
  end

  after do
    FileUtils.remove_entry(@dir) if @dir
  end

  def write(root, body, key, document)
    path = File.join(root, body, "#{key}.jsonld")
    File.write(path, JSON.generate(document))
    path
  end

  it "counts the documents per directory, the organizations among them, and " \
     "states the feeds with the latest time any was read" do
    manifest = described_class.build(dir)
    expect(manifest["documents"]).to eq(3)
    expect(manifest["generated_by"]["relaton"]).to eq(Relaton::VERSION)
    expect(manifest["directories"]).to eq(
      [
        { "dir" => "ietf", "documents" => 1, "organizations" => 0,
          "feeds" => ["datatracker"],
          "fetched_at" => "2026-12-06T04:39:07Z" },
        { "dir" => "iso", "documents" => 2, "organizations" => 1,
          "feeds" => %w[iso-open-data iso-website],
          "fetched_at" => "2026-12-06T04:38:51Z" },
      ],
    )
  end

  it "writes the manifest into the directory and leaves it out of the count " \
     "of a later manifest" do
    path = described_class.write(dir)
    expect(File.basename(path)).to eq("MANIFEST.jsonld")
    expect(JSON.parse(File.read(path))["documents"]).to eq(3)
    expect(described_class.build(dir)["documents"]).to eq(3)
  end
end
