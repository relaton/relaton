# frozen_string_literal: true

require "open3"

RSpec.describe "YAML engine selection" do
  def yeptris_adapter = "Lutaml::Yaml::Adapter::YeptrisAdapter"

  def output_of_clean_process(body)
    script = <<~RUBY
      $LOAD_PATH.replace(#{$LOAD_PATH.inspect})
      #{body}
    RUBY
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", script)
    raise "The subprocess failed: #{stderr}" unless status.success?

    stdout
  end

  def adapter_after(*features)
    requires = features.map { |feature| "require #{feature.inspect}" }
    output_of_clean_process(<<~RUBY)
      #{requires.join("\n")}
      print "\\n", Lutaml::Model::Config.yaml_adapter
    RUBY
      .lines.last
  end

  def yaml_written_with(feature)
    output_of_clean_process(<<~RUBY).split("YAML_START\n").last
      require #{feature.inspect}
      abstract = Relaton::Bib::Abstract.new(content: "a\\n1.1\\tb")
      item = Relaton::Bib::ItemData.new(abstract: [abstract])
      print "YAML_START\\n", Relaton::Bib::Item.to_yaml(item)
    RUBY
  end

  [
    ["relaton/sae"],
    ["relaton", "relaton/db"],
    ["relaton/cloud"],
    ["relaton/store/remote_adapter"],
    ["relaton", "relaton/cli/collection_store"],
    ["lutaml/store", "relaton/sae"],
    ["relaton/sae", "lutaml/store"],
    ["lutaml/store", "relaton"],
    ["relaton", "lutaml/store"],
  ].each do |features|
    it "selects yeptris after #{features.join(', then ')}" do
      expect(adapter_after(*features)).to eq(yeptris_adapter)
    end
  end

  it "writes the same YAML from a flavor alone and from all of relaton" do
    flavor_yaml = yaml_written_with("relaton/sae")

    expect(flavor_yaml).to include("1.1\tb").or include('1.1\tb')
    expect(yaml_written_with("relaton")).to eq(flavor_yaml)
  end

  it "loads lutaml/store only through relaton/yaml_engine" do
    library = File.expand_path("../../lib", __dir__)
    direct_loaders = Dir["#{library}/**/*.rb"].select do |path|
      File.read(path, encoding: "UTF-8").match?(%r{^\s*require "lutaml/store"})
    end

    expect(direct_loaders).to eq(["#{library}/relaton/yaml_engine.rb"])
  end
end
