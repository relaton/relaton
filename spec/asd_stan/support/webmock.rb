require "webmock/rspec"
require "tmpdir"
require "relaton/asd_stan"

# The offline index the consumer specs search: `fixtures/index-v2.yaml`, the
# index the `asd_stan` adapter's producer writes from the listing-page fixture,
# seeded straight into the Relaton::Index pool so no example reads the Pages
# site.
#
# Seeded in `before(:each)`, because `Index::Pool` replaces the pooled entry
# when `actual?` says no.
module AsdStanIndexFixture
  def self.index_type
    @index_type ||= build
  end

  def self.build
    src = File.join(__dir__, "..", "fixtures", "#{Relaton::AsdStan::INDEXFILE}.yaml")
    file = File.join(Dir.mktmpdir("relaton-asd-stan-spec"), "#{Relaton::AsdStan::INDEXFILE}.yaml")
    File.write file, File.read(src, encoding: "UTF-8"), encoding: "UTF-8"
    type = Relaton::Index::Type.new("asd-stan", file: file,
                                              pubid_class: ::Pubid::AsdStan::Identifier)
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
      Relaton::Index.pool.instance_variable_get(:@pool)[:"ASD-STAN"] =
        AsdStanIndexFixture.index_type
    end
    WebMock.reset!
    WebMock.disable_net_connect!
  end

  config.after(:each, :no_index_fixture) do
    Relaton::Index.pool.instance_variable_get(:@pool).delete(:"ASD-STAN")
  end
end
