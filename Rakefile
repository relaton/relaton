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

# The register of a body's units is one YAML file per unit, which is what
# org:parse:iso writes, so the previous snapshot a parse reads is the directory
# the previous run wrote. Where that directory lives is an open ruling
# (relaton/relaton#661), so no data set is committed here.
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

desc "Parse the ISO Open Data feed of technical committees into unit " \
     "records: org:parse:iso[url,previous,out] takes the feed (the published " \
     "one by default), the directory of the previous snapshot's records and " \
     "the directory to write one YAML file per unit into"
task "org:parse:iso", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "org:parse:iso needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Iso
  content = feed_content(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(content, at: Time.now.utc.iso8601, previous: previous)
  puts "Wrote #{parser.write(units, args[:out]).length} unit records " \
       "to #{args[:out]}"
end

# A feed the datatracker states in pages, each naming the next: the records of
# every page, as one content a parse reads. It states a thousand groups at most
# in a page, and twenty of anything else unless a limit is asked for. A file
# that holds the records as they are is read as it is
def paged_content(url)
  records = []
  loop do
    page = JSON.parse(feed_content(url))
    records.concat(page.is_a?(Hash) ? page["objects"] : page)
    following = page.is_a?(Hash) && page["meta"]["next"]
    break unless following

    url = "#{Relaton::Org::Parsers::Ietf::BASE}#{following}"
  end
  JSON.generate(records)
end

desc "Parse the IETF datatracker's register of groups into unit records: " \
     "org:parse:ietf[url,previous,out] takes the register (the published one " \
     "by default), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into. The changes of state " \
     "and the roles of a group are stated per group, so a run reads neither"
task "org:parse:ietf", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:ietf needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Ietf
  groups = paged_content(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  states = feed_content(parser::STATES_URL)
  types = feed_content(parser::TYPES_URL)
  units = parser.parse(
    groups,
    at: at,
    states: states,
    types: types,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(groups, at: at, states: states, types: types)
  File.write(File.join(args[:out], ".set_aside.json"),
             JSON.generate("count" => reading.set_aside.length))
  puts "Read #{JSON.parse(groups).length} groups, wrote #{written} unit " \
       "records to #{args[:out]} and set aside #{reading.set_aside.length} " \
       "rows the exclusions scheme holds as not units"
end

# The IEC list is published as a page and states its rows as HTML behind a
# challenge, so a run reads the rows in the form the parser takes them: a JSON
# array of one object per body, transcribed from the page at
# Relaton::Org::Parsers::Iec::LIST_URL, from a file or a URL
desc "Parse the IEC list of committees into unit records: " \
     "org:parse:iec[url,previous,out] takes the rows of the list as the " \
     "parser reads them (a JSON array transcribed from the page), the " \
     "directory of the previous snapshot's records and the directory to " \
     "write one YAML file per unit into"
task "org:parse:iec", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:iec needs the rows of the list" unless args[:url]
  abort "org:parse:iec needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Iec
  content = feed_content(args[:url])
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(content, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{JSON.parse(content).length} rows, wrote #{written} unit " \
       "records to #{args[:out]}"
end

# A page of an Oracle APEX application, read in the session a cookie names, and
# the session the response set: the pages a page links to carry a checksum of
# the session their links were minted in, so a run reads them in one session
def apex_page(url, cookie = nil)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["Cookie"] = cookie if cookie
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
    http.request(request)
  end
  [response.body, response["set-cookie"] || cookie]
end

# The addresses a page states by the links that name the items given, as the
# page's own address resolves them: an APEX link carries a checksum of its
# session, so it is followed as the page states it and never built
def apex_links(page, url, items)
  Moxml.new.parse_html(page).xpath("//a[@href]").filter_map do |link|
    href = link["href"]
    next unless items.all? { |item| href.include?(item) }

    URI.join(url, href).to_s
  end.uniq
end

# The pages of one register: its active view, as the published listing or the
# file that holds it, and the disbanded view, read by the link the listing
# states in the session it minted it in
def apex_register_pages(register, url)
  source = url || register[:feed_url]
  listing, cookie = if URI(source).scheme
                      apex_page(source)
                    else
                      [feed_content(source), nil]
                    end
  link = cookie &&
    apex_links(listing, source, %w[FSP_DISB,FSP_LANG_ID:YES]).first
  disbanded = link && apex_page(link, cookie).first
  [listing, disbanded]
end

desc "Parse the CEN and CENELEC APEX registers of technical bodies into unit " \
     "records: org:parse:cen[url,previous,out] takes the CEN register (the " \
     "published one by default, or a file that holds its active view; the " \
     "CENELEC register is read as published beside it), the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. Each register's disbanded view is read by the link the " \
     "register states, in the session the register minted it in, so a file " \
     "states none of it. The scope and the secretariat of a body and the " \
     "bodies under it are stated per body, so a run reads none"
task "org:parse:cen", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "moxml"
  require "net/http"
  abort "org:parse:cen needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Cen
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  read = parser::REGISTERS.keys.map do |body|
    listing, disbanded =
      apex_register_pages(parser::REGISTERS.fetch(body),
                          body == "cen" ? args[:url] : nil)
    parsed = parser.parse(listing, at: at, body: body,
                                   disbanded: disbanded, previous: previous)
    [body, parsed]
  end
  units = read.flat_map(&:last)
  written = parser.write(units, args[:out]).length
  bodies = read.map do |body, parsed|
    "#{parsed.length} of the #{body} register"
  end.join(" and ")
  puts "Read #{bodies}, wrote #{written} unit records to #{args[:out]}"
end

# The pages of the public listing's AJAX result, each naming the next by the
# page it asks for: the contents a parse reads, in the order the listing
# states them. A file that holds one page's response as it is is read as it is
def etsi_group_pages
  parser = Relaton::Org::Parsers::Etsi
  pages = []
  page = 1
  loop do
    content = feed_content(format(parser::GROUPS_DATA_URL, page: page))
    pages << content
    following = page + 1
    break unless JSON.parse(content)["results"].to_s
                    .include?("sf_paged=#{following}")

    page = following
  end
  pages
end

desc "Parse ETSI's registers of technical bodies into unit records: " \
     "org:parse:etsi[url,previous,out] takes the selector's page (the " \
     "published one by default, or a file that holds it), the directory of " \
     "the previous snapshot's records and the directory to write one YAML " \
     "file per unit into. The closed register and the pages of the public " \
     "listing are read beside the selector, so a run reads them as published"
task "org:parse:etsi", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:etsi needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Etsi
  listing = feed_content(args[:url] || parser::FEED_URL)
  closed = feed_content(parser::CLOSED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  groups = etsi_group_pages
  at = Time.now.utc.iso8601
  reading = parser::Snapshot.new(listing, closed: closed, groups: groups,
                                          at: at)
  units = parser.parse(listing,
                       closed: closed,
                       groups: groups,
                       at: at,
                       previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{reading.rows.length} rows of the registers, wrote #{written} " \
       "unit records to #{args[:out]} and set aside " \
       "#{reading.set_aside.length} rows and cards the registers hold as " \
       "not units"
end

# A reading of the 3GPP site is a directory of JSON files, one per page read: a
# page of groups holds the page, the word it states for the status of the
# groups it lists and one row per group, and a history of officials holds the
# page, the code it names the group by and one row per officer. The pages are
# HTML tables and page-builder markup the site serializes no other way, so the
# step from a page to its rows is not carried here
def three_gpp_readings(dir)
  Dir[File.join(dir, "*.json")].map do |path|
    File.read(path, encoding: "UTF-8")
  end.partition { |content| JSON.parse(content).key?("groups") }
end

desc "Parse the 3GPP site into unit records: " \
     "org:parse:3gpp[source,previous,out] takes the directory of the " \
     "readings (one JSON file per page of groups and per history of " \
     "officials), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into"
task "org:parse:3gpp", %i[source previous out] do |_t, args|
  require "relaton/org"
  require "json"
  unless args[:source] && args[:out]
    abort "org:parse:3gpp needs a directory to read and one to write into"
  end

  parser = Relaton::Org::Parsers::ThreeGpp
  pages, officials = three_gpp_readings(args[:source])
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(
    pages,
    at: Time.now.utc.iso8601,
    officials: officials,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  puts "Read #{pages.length} pages of groups and #{officials.length} " \
       "histories of officials, wrote #{written} unit records to #{args[:out]}"
end

# A register or a vocabulary of the OGC site, which its WordPress REST API
# states in pages of a hundred records at most: the records of every page, as
# one content a parse reads. It states ten records in a page where a reader asks
# for none, and names no next page in the body of one
def wordpress_content(url)
  records = []
  (1..).each do |page|
    read = JSON.parse(feed_content("#{url}?per_page=100&page=#{page}"))
    break unless read.is_a?(Array)

    records.concat(read)
    break if read.length < 100
  end
  JSON.generate(records)
end

desc "Parse the OGC working groups into unit records: org:parse:ogc[out] " \
     "fetches the two registers the site publishes and the two taxonomies " \
     "their records state an area by, and writes one YAML file per unit into " \
     "the directory given"
task "org:parse:ogc", %i[out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:ogc needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Ogc
  swg = parser::REGISTERS.fetch("standards-working-gr")
  dwg = parser::REGISTERS.fetch("groups")
  units = parser.parse(
    wordpress_content(swg[:page]),
    wordpress_content(dwg[:page]),
    at: Time.now.utc.iso8601,
    swg_areas: wordpress_content(swg[:areas_page]),
    dwg_areas: wordpress_content(dwg[:areas_page]),
  )
  puts "Wrote #{parser.write(units, args[:out]).length} unit records " \
       "to #{args[:out]}"
end

# The two taxonomies a parse of the OASIS register reads beside it: the terms
# of each, as one content. The API states ten terms in a page unless a limit
# is asked for, and the vocabularies outgrow that as the body adds kinds, so
# a run asks for a page of a hundred of each
def oasis_vocabularies(parser)
  [parser::STATUSES_URL, parser::TYPES_URL].map do |url|
    feed_content("#{url}?per_page=100")
  end
end

desc "Parse the OASIS project committee register into unit records: " \
     "org:parse:oasis[url,previous,out] takes the register (the published " \
     "one by default), the directory of the previous snapshot's records and " \
     "the directory to write one YAML file per unit into. The register " \
     "states a unit's status and kind as terms of two taxonomies, so a run " \
     "reads them beside it"
task "org:parse:oasis", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:oasis needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Oasis
  statuses, types = oasis_vocabularies(parser)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(
    wordpress_content(args[:url] || parser::FEED_URL),
    at: Time.now.utc.iso8601,
    statuses: statuses,
    types: types,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  puts "Read #{units.length} committees, wrote #{written} unit records " \
       "to #{args[:out]}"
end

# The register of groups the W3C API states in pages of references, each page
# naming the next, and in one response per group, which the reference names:
# the pages, then the responses of the groups the pages name, as one reading a
# parse takes
def w3c_reads(url)
  pages = w3c_pages(url)
  hrefs = pages.flat_map { |page| JSON.parse(page) }
               .flat_map { |page| page.dig("_links", "groups") || [] }
               .map { |entry| entry["href"] }
  [pages, hrefs.map { |href| feed_content(href) }]
end

# The pages of the register the first page leads to
def w3c_pages(url)
  pages = []
  loop do
    pages << (page = feed_content(url))
    url = JSON.parse(page).dig("_links", "next", "href")
    break unless url
  end
  pages
end

desc "Parse the W3C API's register of groups into unit records: " \
     "org:parse:w3c[url,previous,out] takes the register (the published one " \
     "by default), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into"
task "org:parse:w3c", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:w3c needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::W3c
  pages, groups = w3c_reads(args[:url] || parser::INDEX_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  units = parser.parse(pages, groups, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, groups, at: at)
  puts "Read #{pages.length} pages naming #{reading.hrefs.length} groups, " \
       "wrote #{written} unit records to #{args[:out]} and set aside " \
       "#{reading.unread.length} groups the reading did not read"
end

# A page of the ECSS site, read the way the site answers it: a reader it
# does not name is left waiting by its gateway, so a run names a browser,
# follows the redirects the site states and waits where the site stalls
ECSS_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 " \
                  "Safari/537.36"

def ecss_page(url)
  uri = URI(url)
  5.times do
    response = ecss_read(uri)
    case response
    when Net::HTTPSuccess then return response.body
    when Net::HTTPRedirection
      uri = URI.join(uri, response["location"])
    end
    sleep 5
  end
  abort "org:parse:ecss could not read #{url}"
end

def ecss_read(uri)
  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = ECSS_USER_AGENT
    http.request(request)
  end
end

desc "Parse the ECSS organization pages into unit records: " \
     "org:parse:ecss[url,previous,out] takes the site the pages are read " \
     "from (https://ecss.nl by default), the directory of the previous " \
     "snapshot's records and the directory to write one YAML file per unit " \
     "into. The seats the boards state are stated per body, so a run reads " \
     "none"
task "org:parse:ecss", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:ecss needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Ecss
  base = args[:url] || parser::BASE
  contents = parser::PAGES.to_h do |key, page|
    [key, ecss_page(URI.join("#{base}/", page[:path]).to_s)]
  end
  previous = if args[:previous] && !args[:previous].empty?
               records_in(args[:previous])
             else
               []
             end
  at = Time.now.utc.iso8601
  units = parser.parse(contents, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  set_aside = parser::Snapshot.new(contents, at: at).set_aside
  File.write(File.join(args[:out], ".set_aside.json"), JSON.generate(set_aside))
  puts "Read #{contents.length} pages of the ECSS site, wrote #{written} " \
       "unit records to #{args[:out]} and set aside " \
       "#{set_aside.sum { |row| row['count'] }} rows that are no units"
end

# The pages a run of the ITU parser reads, which the two sectors state on
# pages of their own: the study groups page of each study period the lists
# application still serves, and for each study group it constitutes the
# structure and the management list the application keys by the group and
# the period
ITU_T_LISTS = "https://www.itu.int/net4/ITU-T/lists"
ITU_T_PAGES = "https://www.itu.int/en/ITU-T"
ITU_R_PAGES = "https://www.itu.int/en/ITU-R"
ITU_T_PERIODS = { "2025-2028" => 18, "2022-2024" => 17 }.freeze

# A page of ITU, which answers a plain read with a redirect to the page itself:
# a run follows the redirects and names the page it asked for
def itu_page(url)
  uri = URI(url)
  response = Net::HTTP.get_response(uri)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri)
  end
  Relaton::Org::Parsers::Itu::Page.new(url: url, content: response.body)
end

# The study groups a study groups page constitutes for a study period, by the
# links it makes to their pages
def itu_study_groups_in(page, period)
  Moxml.new.parse_html(page.content).root
    .xpath(".//a[contains(@href,\"studygroups/\")]")
    .filter_map { |link| link["href"][%r{studygroups/#{period}/(\d+)/}, 1] }
    .uniq
end

def itu_t_pages
  indexes = ITU_T_PERIODS.keys.map do |years|
    path = years == "2025-2028" ? "Pages" : "#{years}/Pages"
    itu_page("#{ITU_T_PAGES}/studygroups/#{path}/default.aspx")
  end
  groups = indexes.each_with_index.flat_map do |page, index|
    itu_study_groups_in(page, ITU_T_PERIODS.keys[index])
      .map { |group| [group, ITU_T_PERIODS.values[index]] }
  end
  lists = %w[sgstructure mgmt].to_h do |list|
    [list, groups.map do |group, number|
      itu_page("#{ITU_T_LISTS}/#{list}.aspx?Group=#{group}&Period=#{number}")
    end]
  end
  {
    index: indexes,
    structures: lists["sgstructure"],
    managements: lists["mgmt"],
    histories: [
      itu_page("#{ITU_T_PAGES}/studygroups/2022-2024/09/Pages/default.aspx"),
      itu_page("#{ITU_T_PAGES}/studygroups/2025-2028/17/Pages/history.aspx"),
    ],
    focus_groups: [itu_page("#{ITU_T_PAGES}/focusgroups/Pages/default.aspx")],
    concluded: [itu_page("#{ITU_T_PAGES}/focusgroups/Pages/concluded.aspx")],
  }
end

def itu_r_pages
  index = itu_page("#{ITU_R_PAGES}/study-groups/Pages/default.aspx")
  root = Moxml.new.parse_html(index.content).root
  groups = root.xpath('.//a[contains(@href,"/go/ITU-R/sg")]')
  {
    index: [index],
    structures: groups.filter_map do |link|
      group = link["href"][%r{/sg(\d+)\z}, 1]
      itu_page("#{ITU_R_PAGES}/study-groups/rsg#{group}")
    end,
    disbanded: [
      itu_page("#{ITU_R_PAGES}/study-groups/Pages/Disbanded-Groups.aspx"),
    ],
  }
end

desc "Parse the structure ITU publishes per study period into unit records: " \
     "org:parse:itu[out,sector,previous] takes the directory to write one " \
     "YAML file per unit into, the register to write (itu-t or itu-r: the " \
     "two sectors are two registers of one body and state their structure " \
     "on different pages) and the directory of the previous snapshot's records"
task "org:parse:itu", %i[out sector previous] do |_t, args|
  require "relaton/org"
  require "moxml"
  require "net/http"
  abort "org:parse:itu needs a directory to write into" unless args[:out]
  abort "org:parse:itu needs a sector, itu-t or itu-r" unless args[:sector]

  at = Time.now.utc.iso8601
  sector = args[:sector]
  pages = sector == "itu-t" ? itu_t_pages : itu_r_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  parser = Relaton::Org::Parsers::Itu
  units = parser.parse(pages, at: at, sector: sector, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, at: at, sector: sector)
  File.write(File.join(args[:out], ".set_aside.json"),
             JSON.generate("count" => reading.set_aside.length))
  puts "Wrote #{written} unit records to #{args[:out]} and set aside " \
       "#{reading.set_aside.length} rows the vocabularies hold no role and " \
       "no kind for"
end

# A page of the ASTM site, which answers a plain read with 403 unless the
# reader names a browser, and answers a page that moved with a redirect: a run
# sends a browser's user agent, follows the redirects, names the page it asked
# for, and waits a beat between reads
ASTM_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) " \
                  "Chrome/131.0.0.0 Safari/537.36"
ASTM_DELAY = 1

def astm_page(url)
  sleep ASTM_DELAY
  uri = URI(url)
  response = Net::HTTP.get_response(uri, "User-Agent" => ASTM_USER_AGENT)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri, "User-Agent" => ASTM_USER_AGENT)
  end
  unless response.is_a?(Net::HTTPSuccess)
    abort "org:parse:astm could not read #{url}: #{response.code}"
  end

  Relaton::Org::Parsers::Astm::Page.new(url: url, content: response.body)
end

# The pages of one reading: the listing, and for each committee it states the
# committee's page, the pages of its scope and of its subcommittees that the
# committee page links to, and the page of each subcommittee the subcommittee
# listing links to. The officers pages a committee page links to are never
# read: the register names no person
def astm_pages(listing_url)
  parser = Relaton::Org::Parsers::Astm
  listing = astm_page(listing_url)
  pages = [listing]
  parser.committee_pages_in(listing).each do |url|
    committee = astm_page(url)
    pages << committee
    links = parser.links_in(committee)
    pages << astm_page(links[:scope]) if links[:scope]
    next unless links[:subcommittees]

    subcommittees = astm_page(links[:subcommittees])
    pages << subcommittees
    parser.jurisdiction_pages_in(subcommittees).each do |page|
      pages << astm_page(page)
    end
  end
  pages
end

desc "Parse the ASTM International register of technical committees into " \
     "unit records: org:parse:astm[url,previous,out] takes the listing of " \
     "the committees (the published one by default), the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. A run follows the pages the listing and the committee " \
     "pages link to, and never the officers pages"
task "org:parse:astm", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "org:parse:astm needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Astm
  pages = astm_pages(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(pages, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{pages.length} pages, wrote #{written} unit records to " \
       "#{args[:out]}"
end

# A page of the IEEE SA site, which answers a plain read with a challenge
# unless the reader names a browser, and a page that moved with a redirect: a
# run sends a browser's user agent, follows the redirects, names the page it
# asked for, and waits a beat between reads
IEEE_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) " \
                  "Chrome/131.0.0.0 Safari/537.36"
IEEE_DELAY = 1

def ieee_page(url)
  sleep IEEE_DELAY
  uri = URI(url)
  response = Net::HTTP.get_response(uri, "User-Agent" => IEEE_USER_AGENT)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri, "User-Agent" => IEEE_USER_AGENT)
  end
  unless response.is_a?(Net::HTTPSuccess)
    abort "org:parse:ieee could not read #{url}: #{response.code}"
  end

  Relaton::Org::Parsers::Ieee::Page.new(url: url, content: response.body)
end

# The pages of one reading: the page of the Board, the page of each standing
# committee of the Board that the Board's page states, the listing of the
# Industry Connections and the site of the 802 committee. The activity pages
# the listing links to are never followed: the listing states the activities,
# and the register names no person
def ieee_pages
  parser = Relaton::Org::Parsers::Ieee
  sasb = ieee_page(parser::SASB_URL)
  pages = [sasb, *parser.committee_pages_in(sasb).map { |url| ieee_page(url) }]
  pages << ieee_page(parser::IC_GROUPS_URL)
  pages << ieee_page(parser::LMSC_URL)
  pages
end

desc "Parse the organizational structure IEEE SA publishes into unit " \
     "records: org:parse:ieee[previous,out] takes the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. A run reads the page of the Board and the pages of its " \
     "standing committees it states, the listing of the Industry " \
     "Connections and the site of the 802 committee, and never the officers " \
     "the pages state"
task "org:parse:ieee", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "org:parse:ieee needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Ieee
  pages = ieee_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  units = parser.parse(pages, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, at: at)
  counts = units.group_by { |unit| unit.kind.shared }
                .transform_values(&:length)
                .sort.map { |kind, count| "#{kind}: #{count}" }.join(", ")
  puts "Read #{pages.length} pages, wrote #{written} unit records to " \
       "#{args[:out]} (#{counts}) and set aside " \
       "#{reading.set_aside.sum { |row| row['count'] }} rows that name the " \
       "people the pages state and no record carries"
end

# The pages the UN and UNECE publish, read from a directory of captures: one
# file per page, named by the name a source states it under, and a sources.json
# that states the address each capture was taken from where the capture was
# taken from an archive or a mirror rather than the page itself
def un_captured_pages(source)
  keys = un_page_keys
  Relaton::Org::Parsers::Un::PAGES.to_h do |name, published|
    path = File.join(source, "#{name}.html")
    abort "org:parse:un needs #{path} in the directory it reads" unless
      File.exist?(path)

    stated = JSON.parse(File.read(File.join(source, "sources.json")))[name] if
      File.exist?(File.join(source, "sources.json"))
    [keys.fetch(name), [un_page(stated || published, path)]]
  end
end

# The pages the UN and UNECE publish, fetched as a run fetches them: a plain
# fetch of unece.org answers with a verification page, so a fetch that read
# one is aborted and the runner captures the pages instead
def un_fetched_pages
  Relaton::Org::Parsers::Un::PAGES.to_h do |_name, url|
    content = un_fetch(url)
    next unless content.include?("Attention Required!")

    abort "org:parse:un read a verification page, not #{url}. Capture the " \
          "pages into a directory and pass the directory as the url argument"
  end

  keys = un_page_keys
  Relaton::Org::Parsers::Un::PAGES.to_h do |name, url|
    [keys.fetch(name), [un_page(url)]]
  end
end

# The class of page a reading reads each page as, by the name a source
# states it under
def un_page_keys
  Relaton::Org::Parsers::Un::Snapshot::FEEDS.to_h { |key, feed| [feed, key] }
end

def un_page(url, path = nil, content = nil)
  Relaton::Org::Parsers::Un::Page.new(
    url: url, content: content || File.read(path, encoding: "UTF-8"),
  )
end

def un_fetch(url)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["User-Agent"] = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                          "AppleWebKit/537.36 (KHTML, like Gecko) " \
                          "Chrome/120.0.0.0 Safari/537.36"
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
    http.request(request)
  end
  response.body
end

desc "Parse the organizational structure the UN and UNECE publish into unit " \
     "records: org:parse:un[url,previous,out] takes a directory of captured " \
     "pages (one file per page, named by the name a source states it under, " \
     "with a sources.json stating the address each capture was taken from " \
     "where the capture came from an archive), the directory of the previous " \
     "reading's records and the directory to write one YAML file per unit " \
     "into. Without a directory the run fetches the pages live"
task "org:parse:un", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "org:parse:un needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Parsers::Un
  pages = args[:url] ? un_captured_pages(args[:url]) : un_fetched_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(pages, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Wrote #{written} unit records to #{args[:out]}"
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
