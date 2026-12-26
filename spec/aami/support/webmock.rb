require "webmock/rspec"
require "tmpdir"
require "json"
require "relaton/aami"

# AAMI's index half waits for `Pubid::Aami` (relaton/relaton#951): until the
# grammar lands no record can be indexed, so the consumer specs that search an
# index are conditional on it — see `spec/aami/relaton/aami/bibliography_spec.rb`.
# When it is available, `fixtures/index-v2.yaml` is seeded the way the runtime
# builds it.
module AamiIndexFixture
  def self.index_type
    @index_type ||= build
  end

  def self.build
    src = File.join(__dir__, "..", "fixtures", "#{Relaton::Aami::INDEXFILE}.yaml")
    file = File.join(Dir.mktmpdir("relaton-aami-spec"), "#{Relaton::Aami::INDEXFILE}.yaml")
    File.write file, File.read(src, encoding: "UTF-8"), encoding: "UTF-8"
    type = Relaton::Index::Type.new(:aami, file: file,
                                        pubid_class: ::Pubid::Aami::Identifier)
    type.index # deserialize and sort once, offline
    type.define_singleton_method(:actual?) do |**args|
      args.key?(:pages_url) || args.key?(:url)
    end
    type
  end
end

RSpec.configure do |config|
  config.before(:each) do |example|
    if !example.metadata[:no_index_fixture] && defined?(::Pubid::Aami)
      Relaton::Index.pool.instance_variable_get(:@pool)[:AAMI] =
        AamiIndexFixture.index_type
    end
    WebMock.reset!
    WebMock.disable_net_connect!
  end

  config.after(:each, :no_index_fixture) do
    Relaton::Index.pool.instance_variable_get(:@pool).delete(:AAMI)
  end
end
