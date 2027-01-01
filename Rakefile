# frozen_string_literal: true

require "bundler/gem_tasks" # build / install / release for the `relaton` gem
require "etc" # Etc.nprocessors — default worker count for parallel `rake spec`
require_relative "tasks/spec_reporter"

# Each flavor's specs live in spec/<flavor>/ and run self-contained against the
# single gem (CWD = spec/<flavor> so their relative fixture/cassette/grammar
# paths resolve). `rake spec` runs them all; `rake spec:iso` runs one. Only dirs
# that actually hold a *_spec.rb are suites (skips e.g. spec/vcr_cassettes/).
#
# spec/corpus is the identifier-model property suite: it downloads every
# flavor's full published index and takes minutes per flavor, so it is a
# scheduled conformance job (`rake spec:corpus`), not part of the per-PR matrix.
CORPUS_SPECS = %w[corpus].freeze
FLAVOR_SPECS = Dir["spec/*/"]
  .select { |d| !Dir.glob("#{d}**/*_spec.rb").empty? }
  .map { |d| File.basename(d) }
  .reject { |name| CORPUS_SPECS.include?(name) }
  # spec/cli and spec/render ship their own spec_helpers and run through
  # spec:cli / spec:render after the parallel flavor run, not through it.
  .reject { |name| %w[cli render].include?(name) }
  .sort.freeze

# Single-flavor runs stream live output (already scannable when debugging one).
def run_flavor_spec(name)
  Dir.chdir("spec/#{name}") { system("bundle exec rspec -I . .") }
end

# Run one flavor capturing its combined output + wall-clock time, returning a
# SpecReporter::Result. Uses IO.popen's `chdir:` spawn option instead of
# Dir.chdir so it is thread-safe (Dir.chdir mutates process-global CWD) — the
# parallel runner calls this from worker threads. VERBOSE output is printed as a
# grouped block by the on_result callback in :spec, not streamed here.
def capture_flavor_spec(name)
  output = +""
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  IO.popen("bundle exec rspec -I . .", chdir: "spec/#{name}",
                                       err: %i[child out]) do |io|
    io.each_line { |line| output << line }
  end
  ok = $?.success? # $? is thread-local, so this is safe under the pool
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  SpecReporter::Result.new(
    name: name, passed: ok, output: output, seconds: elapsed,
    summary: SpecReporter.summary_line(output)
  )
rescue StandardError => e
  # The worker MUST NOT raise (run_suites joins in creation order, so one raise
  # would leak the other threads and drop their results). Infra failures — e.g.
  # rspec/bundle not spawnable — become a failed Result so the run reports.
  SpecReporter::Result.new(
    name: name, passed: false, output: "#{e.class}: #{e.message}",
    seconds: Process.clock_gettime(Process::CLOCK_MONOTONIC) - started,
    summary: nil
  )
end

namespace :spec do
  FLAVOR_SPECS.each do |name|
    desc "Run spec/#{name}"
    task(name) { abort "spec/#{name} failed" unless run_flavor_spec(name) }
  end

  # Refresh the 3GPP suite's offline index. Cuts a curated subset from the
  # published index and converts each id to its pubid hash — see
  # tasks/index_fixture_3gpp.rb for what each document group is for.
  desc "Refresh spec/3gpp/fixtures/index-v2.zip from relaton-data-3gpp"
  task :update_index_3gpp do
    require_relative "tasks/index_fixture_3gpp"
    require_relative "lib/relaton/3gpp"
    # Named from INDEXFILE, so the next index version bump moves the fixture
    # with it instead of silently writing the old name.
    path = "spec/3gpp/fixtures/#{Relaton::ThreeGpp::INDEXFILE}.zip"
    count = IndexFixture3gpp.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # Refresh the OGC suite's offline index. Copies the whole published index
  # (~1,258 rows) and converts each string id to its pubid hash — see
  # tasks/index_fixture_ogc.rb for why it is not curated.
  desc "Refresh spec/ogc/fixtures/index-v2.zip from relaton-data-ogc"
  task :update_index_ogc do
    require_relative "tasks/index_fixture_ogc"
    require_relative "lib/relaton/ogc"
    # Named from INDEXFILE, so the next index version bump moves the fixture
    # with it instead of silently writing the old name.
    path = "spec/ogc/fixtures/#{Relaton::Ogc::INDEXFILE}.zip"
    count = IndexFixtureOgc.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # Refresh the XSF suite's offline index. Copies the whole published index and
  # converts each string id to its pubid hash — see tasks/index_fixture_xsf.rb
  # for the two non-document rows it drops.
  desc "Refresh spec/xsf/fixtures/index-v2.zip from relaton-data-xsf"
  task :update_index_xsf do
    require_relative "tasks/index_fixture_xsf"
    require_relative "lib/relaton/xsf"
    path = "spec/xsf/fixtures/#{Relaton::Xsf::INDEXFILE}.zip"
    count = IndexFixtureXsf.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # Refresh the ECMA suite's offline index. Copies the whole published index
  # (804 rows) verbatim — see tasks/index_fixture_ecma.rb for why it is not
  # curated.
  desc "Refresh spec/ecma/fixtures/index-v2.zip from relaton-data-ecma"
  task :update_index_ecma do
    require_relative "tasks/index_fixture_ecma"
    require_relative "lib/relaton/ecma"
    # Named from INDEXFILE, so the next index version bump moves the fixture
    # with it instead of silently writing the old name.
    path = "spec/ecma/fixtures/#{Relaton::Ecma::INDEXFILE}.zip"
    count = IndexFixtureEcma.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # Refresh the CalConnect suite's offline index. Copies the whole published
  # index (191 rows) verbatim — see tasks/index_fixture_calconnect.rb for why it
  # is not curated.
  desc "Refresh spec/calconnect/fixtures/index-v2.zip from relaton-data-calconnect"
  task :update_index_calconnect do
    require_relative "tasks/index_fixture_calconnect"
    require_relative "lib/relaton/calconnect"
    # Named from INDEXFILE, so the next index version bump moves the fixture
    # with it instead of silently writing the old name.
    path = "spec/calconnect/fixtures/#{Relaton::Calconnect::INDEXFILE}.zip"
    count = IndexFixtureCalconnect.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # Refresh the OASIS suite's offline index. Copies the whole published index
  # (605 rows) verbatim — see tasks/index_fixture_oasis.rb for why it is not
  # curated.
  desc "Refresh spec/oasis/fixtures/index-v2.zip from relaton-data-oasis"
  task :update_index_oasis do
    require_relative "tasks/index_fixture_oasis"
    require_relative "lib/relaton/oasis"
    # Named from INDEXFILE, so the next index version bump moves the fixture
    # with it instead of silently writing the old name.
    path = "spec/oasis/fixtures/#{Relaton::Oasis::INDEXFILE}.zip"
    count = IndexFixtureOasis.build(path)
    puts "Wrote #{count} rows to #{path}"
  end

  # The identifier-model conformance job (docs/identifier-model.adoc). Runs
  # against each flavor's FULL published corpus, which means network access and
  # minutes of parsing; keep it out of the per-PR matrix. CORPUS=nist,oasis
  # narrows the run.
  desc "Run the corpus property suite (full published corpora; network)"
  task :corpus do
    abort "spec:corpus failed" unless run_flavor_spec("corpus")
  end

  # The relaton-cli and relaton-render suites moved into spec/cli and
  # spec/render and ride the root bundle: both codebases ship inside the
  # relaton gem (lib/relaton/cli, lib/relaton/render).
  desc "Run the relaton CLI spec suite"
  task :cli do
    # Own spec_helper: the root .rspec pulls the flavor suites' helper,
    # which the CLI suite does not use.
    sh "bundle exec rspec --require ./spec/cli/spec_helper spec/cli"
  end

  desc "Run the relaton-render spec suite"
  task :render do
    sh "bundle exec rspec --require ./spec/render/spec_helper spec/render"
  end

  # Rebuild the relaton CLI's frontend bundle (Vite -> dist). The dist is
  # committed so the gem build needs no Node; refresh it whenever
  # lib/relaton/cli/frontend/src changes and commit the result.
  front_dir = File.expand_path("lib/relaton/cli/frontend", __dir__)
  desc "Build the relaton CLI frontend bundle into lib/relaton/cli/frontend/dist"
  task :build_frontend do
    Dir.chdir(front_dir) do
      sh "npm ci"
      sh "npm run build"
    end
  end

  # Everything: the parallel flavor run, then relaton-cli. Rake::Task[...] looks
  # up by full name from root, so "spec" is the top-level flavor task (not
  # spec:spec). Fails fast — the flavor task aborts on red before cli runs.
  desc "Run every flavor suite (parallel) then the cli and render suites"
  task :all do
    Rake::Task["spec"].invoke
    Rake::Task["spec:cli"].invoke
    Rake::Task["spec:render"].invoke
  end
end

namespace :grammar do
  desc "Generate grammar/ from the relaton-models commit in grammar/UPSTREAM " \
       "(network; needs git and Java)"
  task :sync do
    require_relative "tasks/grammar_sync"
    GrammarSync.sync
    puts "Generated grammar/ from relaton-models #{GrammarSync.pinned_commit}"
  end

  desc "Fail if grammar/ differs from the relaton-models commit in " \
       "grammar/UPSTREAM (network; needs git and Java)"
  task :check do
    require_relative "tasks/grammar_sync"
    drift = GrammarSync.check
    drift.each { |kind, names| puts "#{kind}: #{names.join(', ')}" }
    if drift.any?
      abort "grammar/ differs from relaton-models " \
            "#{GrammarSync.pinned_commit} - run rake grammar:sync"
    end

    puts "grammar/ matches relaton-models #{GrammarSync.pinned_commit}"
  end

  desc "Compile relaton-models main into DIR and write the compiled commit " \
       "into DIR/UPSTREAM (network; needs git and Java). The nightly job " \
       "runs the suites against DIR through RELATON_GRAMMAR_DIR (relaton#891)"
  task :nightly, %i[dir] do |_t, args|
    require_relative "tasks/grammar_sync"
    dir = args[:dir]
    abort "grammar:nightly needs a directory, e.g. " \
          "rake 'grammar:nightly[tmp/grammar]'" unless dir

    sha = GrammarSync.generate(commit: "main", dir: dir)
    File.write File.join(dir, "UPSTREAM"), "#{sha}\n"
    puts "Compiled relaton-models #{sha} into #{dir}"
  end
end

# The register of a body's units is one YAML file per unit, as the gatherers
# of relaton/org-gatherers write it, so the previous snapshot a parse reads is
# the directory the previous run wrote. Where that directory lives is an open
# ruling (relaton/relaton#661), so no data set is committed here.
def records_in(dir)
  Dir[File.join(dir, "*.yaml")].map do |path|
    Relaton::Org::Unit.from_yaml(File.read(path, encoding: "UTF-8"))
  end
end

# The feed as it is published, or a file that holds a snapshot of it
def feed_content(source)
  uri = URI(source)
  uri.scheme ? Net::HTTP.get(uri) : File.read(source, encoding: "UTF-8")
end

# The artifacts generated from the unit record and its table of alignments
# (lib/relaton/org/alignments.yaml): the SHACL shapes, the JSON Schema, the OWL
# ontology and the JSON-LD context. They are committed under
# lib/relaton/org/generated/, as the CLI's frontend dist is committed, so a
# consumer needs no generator run — and spec/org fails while the committed
# copies and a fresh generation differ.
namespace :org do
  desc "Regenerate the org unit record's shapes, schema, ontology and context"
  task :generate do
    require "relaton/org"
    written = Relaton::Org::Schema.write
    puts "Wrote #{written.keys.join(', ')} to #{Relaton::Org::Schema::DIR}"
  end

  desc "Fail if the generated org unit record artifacts are stale"
  task :check do
    require "relaton/org"
    stale = Relaton::Org::Schema.stale
    abort "stale: #{stale.join(', ')} — run rake org:generate" if stale.any?

    puts "The org unit record artifacts are current."
  end
end

# The directory a register holds one YAML file per unit in, which is what
# every org:parse:<body> task writes and what org:index reads
desc "Load a directory of unit records into the index and report its " \
     "counts: org:index[dir] prints the records and the units by body, " \
     "kind and status, and the units resolved across registers"
task "org:index", %i[dir] do |_t, args|
  require "relaton/org"
  unless args[:dir]
    abort "org:index needs the directory of unit records to load"
  end

  index = Relaton::Org::Index.load(args[:dir])
  result = Relaton::Org::Query.new(index).list
  puts "Loaded #{index.records.length} records into " \
       "#{index.groups.length} units from #{args[:dir]}"
  puts "Units resolved across registers: #{index.cross_register_units}"
  result.facets.each do |name, facet|
    puts "By #{name}:"
    facet.sort_by { |value, count| [-count, value] }.each do |value, count|
      puts "  #{value}: #{count}"
    end
  end
end

# The register surface a consumer can pin (the critique's D8): one
# MANIFEST.yaml at the root of a register, one entry per register directory
desc "Write the register's MANIFEST.yaml: org:manifest[dir] takes the root " \
     "of the register"
task "org:manifest", %i[dir] do |_t, args|
  require "relaton/org"
  unless args[:dir]
    abort "org:manifest needs the root directory of the register"
  end

  path = Relaton::Org::Manifest.write(args[:dir])
  manifest = YAML.load_file(path)
  puts "Wrote #{path}: #{manifest.fetch('registers').length} register " \
       "directories, #{manifest.fetch('registers').sum { |entry| entry['records'] }} " \
       "records"
end

# The snapshot of a directory of vProfile documents (the data of
# relaton/data-sdo-metadata): one MANIFEST.jsonld at its root
desc "Write the MANIFEST.jsonld of a directory of profile documents: " \
     "vprofile:manifest[dir] takes the root of the directory"
task "vprofile:manifest", %i[dir] do |_t, args|
  require "relaton/vprofile"
  unless args[:dir]
    abort "vprofile:manifest needs the root directory of the documents"
  end

  manifest = Relaton::VProfile::Manifest.write(args[:dir])
  puts "Wrote #{manifest}"
end

# The validation of a directory of vProfile documents, as the register
# runs it before it serves a snapshot
desc "Validate a directory of profile documents: " \
     "vprofile:validate[dir] takes the root of the directory"
task "vprofile:validate", %i[dir] do |_t, args|
  require "relaton/vprofile"
  unless args[:dir]
    abort "vprofile:validate needs the root directory of the documents"
  end

  validator = Relaton::VProfile::Validator.validate(args[:dir])
  puts validator.report
  abort "vprofile:validate found #{validator.errors.size} errors" unless validator.ok?
end

# The site of a directory of vProfile documents: the structure of every
# body the directory holds, rendered as static HTML
desc "Render the site of a directory of profile documents: " \
     "vprofile:site[dir,out] takes the root of the documents and the " \
     "directory to write the site into"
task "vprofile:site", %i[dir out] do |_t, args|
  require "relaton/vprofile"
  unless args[:dir]
    abort "vprofile:site needs the root directory of the documents"
  end
  unless args[:out]
    abort "vprofile:site needs a directory to write the site into"
  end

  index = Relaton::VProfile::Site.render(args[:dir], args[:out])
  puts "Wrote the site: #{index}"
end

# One convention for the validity of an inferred status: an inferred
# assignment holds from the date of the snapshot that states it. The records
# of a register directory gain that date from the fetch time of the source
# each was read from.
desc "Backfill valid.from on the inferred statuses of a register directory " \
     "from the fetch time of the source: org:backfill-validity[dir] takes " \
     "the directory of unit records"
task "org:backfill-validity", %i[dir] do |_t, args|
  require "relaton/org"
  unless args[:dir]
    abort "org:backfill-validity needs the directory of unit records"
  end

  result = Relaton::Org::Backfill.run(args[:dir])
  puts "Filled #{result} in #{args[:dir]}"
end

# A unit-to-unit fact is a relation, not a liaison (the critique's D4): the
# three BSI mirror committees carry mirror-of inside liaisons, where the
# liaison scheme holds no such value. The task moves every liaison whose type
# is a shared value of the functions scheme into relations.
desc "Move the liaisons whose type is a document function into relations: " \
     "org:migrate-relations[dir] takes the directory of unit records"
task "org:migrate-relations", %i[dir] do |_t, args|
  require "relaton/org"
  unless args[:dir]
    abort "org:migrate-relations needs the directory of unit records"
  end

  result = Relaton::Org::Migration.run(args[:dir])
  puts "Moved #{result} in #{args[:dir]}"
end

# Every fact of a record names what it was read from (the critique's D5),
# where the record states one source: the run stamps the facts of every
# record whose sources hold one entry with it, and leaves the records that
# carry several sources for stating which fact rested on which reading.
desc "Stamp each fact of the records that name one source with it: " \
     "org:migrate-provenance[dir] takes the directory of unit records"
task "org:migrate-provenance", %i[dir] do |_t, args|
  require "relaton/org"
  unless args[:dir]
    abort "org:migrate-provenance needs the directory of unit records"
  end

  result = Relaton::Org::Provenance.run(args[:dir])
  puts "Stamped #{result} in #{args[:dir]}"
end

# The SDOs state their own records as vCard 4.0 (relaton/data-sdo-metadata), the
# format the vProfile succeeds. One vCard is one organization document,
# written at <out>/<slug>/main.jsonld.
#
# The identifier of a document is MINTED from the card, because a vCard states
# no identifier a profile can carry: the slug is the part of the card's UID
# before "-vcard-" (iso, iec, itu-t), or the abbreviation the card's ORG states
# where the UID states none, and the identifier is
# https://relaton.org/orgs/<slug>.
# That form is a rule, not a convention: the organizational register of relaton
# states the parent of a unit as exactly that identifier (a unit of ITU-T states
# https://relaton.org/orgs/itu-t), so a document minted any other way states an
# organization nothing refers to.
#
# The name of the information entry is the card's FN, localized where the
# language of a name is known and written as a plain string where it is not; the
# abbreviation is the first component of ORG; the address, the telephone number,
# the email address and the website are the contacts of the entry, which the
# card dates from DTSTART to DTEND.
desc "Write one vProfile organization document per vCard of a file: " \
     "vprofile:from-vcf[input,out] takes the vCard 4.0 file and the directory to " \
     "write one JSON-LD document per vCard into"
task "vprofile:from-vcf", %i[input out] do |_t, args|
  require "relaton/vprofile"
  abort "vprofile:from-vcf needs a vCard file to read" unless args[:input]
  abort "vprofile:from-vcf needs a directory to write into" unless args[:out]

  report = Relaton::VProfile::Converters::FromVcf
    .convert(args[:input], args[:out])
  puts report
end
# The register of organizational units of relaton (relaton/org-units-data) holds
# one YAML record per unit. One record is one organization document, written at
# <out>/<body>/<key>.jsonld from the last two segments of the unit's uid
# (https://relaton.org/units/itu-t/tsag -> itu-t/tsag.jsonld); the identifier is
# the unit's own uid, which the register declares stable.
#
# Every register unit is a part of its body, so its type in the profile is
# `group`, and it is `division` where its kind is one of the governing organs
# the kinds scheme groups in its governance family -- the assemblies, councils,
# boards, committees, bureaux and secretariats that administer a body rather
# than do its work. The family is read from the scheme (lib/relaton/org/
# schemes/kinds.yaml), so a concept the scheme adds to the family needs no
# change here.
#
# The members, posts, secretariats, liaisons, relations, charters and contacts
# of a record are not carried: the persons wave carries them. The task reports
# their counts as deferred, and reports what it set aside.
desc "Write one vProfile organization document per unit of a register: " \
     "vprofile:from-register[dir,out] takes the directory of unit records and the " \
     "directory to write one JSON-LD document per unit into"
task "vprofile:from-register", %i[dir out] do |_t, args|
  require "relaton/org"
  require "relaton/vprofile"
  abort "vprofile:from-register needs a directory of unit records" unless args[:dir]
  abort "vprofile:from-register needs a directory to write into" unless args[:out]

  converter = Relaton::VProfile::Converters::FromRegister
  report = converter.convert(args[:dir], args[:out])
  puts report
end

desc "Run every flavor's spec suite in parallel " \
     "(JOBS=N sets workers, JOBS=1 = sequential; VERBOSE=1 dumps each suite)"
task :spec do
  jobs = SpecReporter.job_count(ENV["JOBS"], Etc.nprocessors,
                                FLAVOR_SPECS.length)
  puts "Running #{FLAVOR_SPECS.length} flavor suites across #{jobs} job(s) " \
       "(JOBS=N to change, VERBOSE=1 to dump each suite)...\n\n"

  # Suites finish out of order under the pool, so print a full status line per
  # suite as it completes (guarded by the runner's mutex), and — with VERBOSE —
  # its whole captured output as one grouped block (no interleaving).
  on_result = lambda do |result|
    status = result.passed ? "PASS" : "FAIL"
    summary = result.summary || "no examples run"
    puts "  #{"spec/#{result.name}".ljust(22)} ... #{status}  " \
         "(#{summary})  [#{SpecReporter.format_duration(result.seconds)}]"
    print result.output if ENV["VERBOSE"]
  end

  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  results = SpecReporter.run_suites(
    FLAVOR_SPECS, jobs: jobs,
    worker: method(:capture_flavor_spec), on_result: on_result
  )
  wall = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

  puts SpecReporter.report(results)
  puts "  wall: #{SpecReporter.format_duration(wall)} " \
       "(across #{jobs} job(s))"
  abort unless results.all?(&:passed)
end

desc "Build the relaton gem (ships lib/relaton/cli and its committed frontend dist)"
task :build_all do
  Rake::Task["build"].invoke
end

task default: "spec:all"
