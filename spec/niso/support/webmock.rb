require "webmock/rspec"
require "tmpdir"
require "relaton/niso"

# The offline index the consumer specs search: `fixtures/index-v2.yaml`, the
# index that `Relaton::Niso::DataFetcher` writes from the Crossref page
# fixtures (`fixtures/crossref/`), seeded straight into the Relaton::Index
# pool so no example reads the Pages site.
#
# Built with `pubid_class: ::Pubid::Identifier`, as the runtime builds it: the
# index carries both `Pubid::Niso` rows and `Pubid::Ansi` rows for the joint
# ANSI/NISO designations. Re-seeded in `before(:each)`, because `Index::Pool`
# replaces the pooled entry when `actual?` says no, and the data-fetcher
# examples ask for the same pool slot with `file:` only.
module NisoIndexFixture
  def self.index_type
    @index_type ||= build
  end

  def self.build
    src = File.join(__dir__, "..", "fixtures", "#{Relaton::Niso::INDEXFILE}.yaml")
    file = File.join(Dir.mktmpdir("relaton-niso-spec"), "#{Relaton::Niso::INDEXFILE}.yaml")
    File.write file, File.read(src, encoding: "UTF-8"), encoding: "UTF-8"
    type = Relaton::Index::Type.new(:niso, file: file,
                                           pubid_class: ::Pubid::Identifier)
    type.index # deserialize and sort once, offline
    type.define_singleton_method(:actual?) do |**args|
      args.key?(:pages_url) || args.key?(:url)
    end
    type
  end
end

RSpec.configure do |config|
  config.before(:each) do |example|
    unless example.metadata[:no_index_fixture]
      Relaton::Index.pool.instance_variable_get(:@pool)[:NISO] =
        NisoIndexFixture.index_type
    end
    WebMock.reset!
    WebMock.disable_net_connect!
  end

  config.after(:each, :no_index_fixture) do
    Relaton::Index.pool.instance_variable_get(:@pool).delete(:NISO)
  end
end
