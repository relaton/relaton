require "webmock/rspec"
require "tmpdir"
require "relaton/csa"

# The offline index the consumer specs search: `fixtures/index-v2.yaml` — the
# rows a producer would write for the three fixture records — seeded straight
# into the Relaton::Index pool so no example reads the Pages site.
#
# Seeded in `before(:each)`, because `Index::Pool` replaces the pooled entry
# when `actual?` says no.
module CsaIndexFixture
  def self.index_type
    @index_type ||= build
  end

  def self.build
    src = File.join(__dir__, "..", "fixtures", "#{Relaton::Csa::INDEXFILE}.yaml")
    file = File.join(Dir.mktmpdir("relaton-csa-spec"), "#{Relaton::Csa::INDEXFILE}.yaml")
    File.write file, File.read(src, encoding: "UTF-8"), encoding: "UTF-8"
    type = Relaton::Index::Type.new(:csa, file: file,
                                          pubid_class: ::Pubid::Csa::Identifier)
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
      Relaton::Index.pool.instance_variable_get(:@pool)[:CSA] =
        CsaIndexFixture.index_type
    end
    WebMock.reset!
    WebMock.disable_net_connect!
  end

  config.after(:each, :no_index_fixture) do
    Relaton::Index.pool.instance_variable_get(:@pool).delete(:CSA)
  end
end
