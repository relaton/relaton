# The native JSON dump face lets control characters through raw or crashes
# the VM on arm64-darwin (leptris/yeptris#1844), and bibliographic data
# reaches every writer: log lines, index rows, request bodies, cache keys.
# Until that fix ships no library code writes through it; reads stay on
# yeptris.
describe "the library's JSON writers" do
  it "never call the native dump face" do
    lib = File.expand_path("../../lib", __dir__)
    offenders = Dir[File.join(lib, "**/*.rb")].select do |path|
      File.read(path).include?("Yeptris::JSON.dump")
    end
    expect(offenders).to be_empty
  end
end
