# frozen_string_literal: true

# The load of a whole register measured, not asserted on a tight number: the
# register is relaton/org-units-data, one YAML file per unit, held at
# ORG_REGISTER_DIR where it is not at the default path. The suite runs without
# it; with it, the example prints the elapsed time, the records, the units the
# identity resolves across registers and the memory the index keeps.
RSpec.describe "Relaton::Org::Index.load over the whole register" do
  dir = ENV.fetch("ORG_REGISTER_DIR", "/tmp/org-units-register")

  before { skip "no register at #{dir}" unless Dir.exist?(dir) }

  it "loads the register in seconds and reports the measurement" do
    rss = lambda do
      `ps -o rss= -p #{Process.pid}`.to_i
    rescue StandardError
      0
    end

    before_kb = rss.call
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    index = Relaton::Org::Index.load(dir)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    kept_kb = rss.call - before_kb

    puts format(
      "loaded %d records from %s in %.2f s into %d units " \
      "(%d resolved across registers), index memory about %d MB",
      index.records.length, dir, elapsed, index.groups.length,
      index.cross_register_units, kept_kb / 1024
    )

    expect(index.records).not_to be_empty
    expect(index.groups).not_to be_empty
  end
end
