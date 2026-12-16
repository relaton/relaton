require "fileutils"
require "tmpdir"
require "webmock/rspec"
require "relaton/bsh"

# The offline index fixture is served over WebMock at the published URL, so
# every lookup exercises the real Relaton::Index download/serialize path — no
# test double. A fresh storage directory per example keeps the 24 h cache from
# leaking between examples.
RSpec.configure do |config|
  config.before(:each) do
    dir = Dir.mktmpdir("relaton-bsh-spec")
    @bsh_storage_dir = dir
    Relaton::Index.configure do |c|
      c.storage_dir = dir
      c.sqlite_index = false
      c.build_sidecar_in_child = false
    end
    Relaton::Index.close(:bsh)
    WebMock.reset!
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  config.after(:each) do
    FileUtils.remove_entry(@bsh_storage_dir) if @bsh_storage_dir && File.directory?(@bsh_storage_dir)
  end
end
