# nist — architecture notes

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

relaton-nist is a Ruby gem that retrieves and manages NIST (National Institute of Standards and Technology) bibliographic metadata as part of the Relaton ecosystem. Data sources include the NIST Cybersecurity Resource Center (CSRC) and the NIST Library (MARC21/MODS XML).

## Development Commands

```bash
# Install dependencies
bundle install

# Run all tests (any of these)
rake
rake spec
bundle exec rspec

# Run a single test file
bundle exec rspec spec/relaton/nist/item_spec.rb

# Run a specific test by line number
bundle exec rspec spec/relaton/nist/item_spec.rb:10

# Interactive console with gem loaded
bin/console

# Lint (uses Ribose OSS rubocop config)
bundle exec rubocop
```

## Architecture

### Module Structure

All classes live under `Relaton::Nist` (entry point: `require 'relaton/nist'`).

### Lutaml-Model Serialization

All data models inherit from `Lutaml::Model::Serializable` and use declarative attribute/mapping DSL for XML and YAML serialization. The base bibliographic types come from `relaton-bib` (aliased as `Bib`).

**Core model hierarchy**:
- `Bib::Item` → `Relaton::Nist::Item` (`model ItemData`)
  - `Relaton::Nist::Bibitem` (includes `Bib::BibitemShared`)
  - `Relaton::Nist::Bibdata` (includes `Bib::BibdataShared`)
- `Bib::ItemData` → `Relaton::Nist::ItemData`

**NIST-specific extensions** (under `lib/relaton/nist/`):
- `Ext` — extension block holding doctype, comment period (extends `Bib::Ext`)
- `Date` — adds `abandoned` and `superseded` date types (extends `Bib::Date`)
- `Relation` — adds `obsoletedBy`, `supersedes`, `supersededBy` relation types (extends `Bib::Relation`)
- `CommentPeriod` — from/to/extended date ranges (extends `Lutaml::Model::Serializable`)
- `Doctype` — currently only `standard` (extends `Bib::Doctype`)

**Search/retrieval layer** (extends `relaton-core`):
- `Bibliography` — class methods `search(text, year, opts)` and `get(code, year, opts)`
- `HitCollection` < `Core::HitCollection` — searches GitHub index + CSRC JSON
- `Hit` < `Core::Hit` — lazily resolves items via `Scraper`
- `Processor` < `Core::Processor` — Relaton plugin interface (`get`, `fetch_data`, `from_xml`, `from_yaml`)

**Data fetching/parsing**:
- `DataFetcher` < `Core::DataFetcher` — fetches NIST Tech Pubs MODS XML from GitHub releases. `#source_url(source)` builds the download URL: with no tag (nil/blank/`"latest"`) it uses GitHub's `releases/latest/download/allrecords-MODS.xml` redirect, so the `relaton-data-nist` crawler auto-picks up new releases without a gem release; passing a concrete tag (e.g. `"June2026"`) pins that release. The `source` flows from `Core::DataFetcher.fetch(source)` → `#fetch(source)` → `#fetch_tech_pubs(source)` (the crawler workflow's `args` input can supply it).
  - **Per-record resilience (mirrors the ISO flavor).** A single bad record must never abort the crawl. `#write_file` skips (never `id.content`-crashes on) a record whose MODS entry yields **no docidentifier** (e.g. a DOI stored only in `<identifier type="doi">`, which `ModsParser#parse_doi` doesn't read), and records ids that `#pubid` can't parse (new series like `NIST RB`/`NIST CHIPS`) as "not indexed" — the YAML is still written, only the index-v2 entry is skipped. Both classes accumulate in `#failures`; the `#report_errors` override emits each at `:error` (via `#log_error` → `Util.error`), which the shared `Core::DataFetcher` gh_issue machinery turns into one "Error fetching documents" GitHub issue in CI (`GITHUB_REPOSITORY` + `GITHUB_TOKEN`). `#pubid` no longer warns per-failure; reporting is centralized in `#report_errors`.
  - **Draft-stage rows come from CSRC (relaton#313).** The MODS collection has no draft records, so `#fetch_csrc` adds the CSRC pubs-export feed (`PubsExport.instance.data`) after the MODS pass. It builds each row **exactly as the runtime builds a CSRC hit** — `HitCollection#hit_data` (which calls `#pubs_export_id`) → `Scraper.parse_page` — so the crawled id and the live id are one string, with the stage, revision and update from the row's uri and DOI (`NIST FIPS 197/Upd1 ipd`, `NIST SP 800-108r1 ipd`, `NIST SP 1800-12 2pd`). Only a row whose id carries a **stage** is written; finals come from MODS, so a CSRC row never shadows a base document. On the 914-row fixture feed this writes 302 staged records. Don't go back to a hand-built `"NIST #{series} #{docnumber} #{stage}"` id: it dropped the numbered drafts (`2pd`…), the `/UpdN`, and spelled revisions `Rev. 1`. A stage that CSRC does not list (e.g. `NIST FIPS 197 fpd`) still answers through the consumer's #303 family fallback. Three more rules: `#csrc_bib` clears the `fetched` date the runtime stamps, or every draft changes each day and `Core#force_write` rewrites ~300 files per incremental crawl; CSRC lists a republished draft twice (`…/ipd` and `…/ipd-(1)`, one DOI, so one id), so each id is written once and the plain uri wins; and only the build step is rescued (to a `#failures` entry) — a write error stops the crawl, as in the MODS pass. `#pubs_export_id` must not mutate its row (`sub`, not `sub!`): the crawler and the runtime share the `PubsExport` data.
  - **A CSRC relation names the related document (relaton#314).** `Scraper#related_id` finds the related feed row by its uri and derives its id with `HitCollection.pubs_export_id` (the class method the instance method delegates to). The entry's own `docidentifier` drops the update and the part, and the hit's code is the record's own id, so neither is the related id. `HitCollection#search_filter` ends in an `ensure` that returns `arr`: every branch must set `arr`, because an earlier `return` is overridden there.
  - **CSWP comes from CSRC, not the NIST Library (relaton-nist#104).** The NIST Library announced CSWP data, but its MODS release (`allrecords-MODS.xml`, and the MARC `allrecords.xml`) holds **no** CSWP record — 0 on the Sept2026 release. It publishes CSWPs only as RIS/BibTeX files under `bib/` on its `nist-pages` branch. So the index has only the CSRC draft CSWP rows (`#fetch_csrc`), and a final CSWP answers from CSRC at runtime: `HitCollection#search` asks the CSRC feed (`from_json`) and asks the index (`from_ga`) only when CSRC gives no hit. That is the chosen rule — CSRC wins, no merge — because CSRC lists every numbered CSWP with more metadata (affiliations, status, supersedes, comment period). `hit_collection_spec.rb` pins the CSRC answer.
  - **Legacy dated CSWP ids and CSWP translations come from a static table (relaton#406).** CSRC lists neither the ~30 **legacy dated ids** (`NIST CSWP 01142020`, the same paper as `CSWP 9`, from before NIST numbered the series) nor the translations (`NIST.CSWP.6.spa`). `cswp.yaml` holds both, built once from the 84 RIS files (header of the file says how), and `Cswp` reads it. `Bibliography.get` asks `Cswp.lookup` **first** — the parenthetical-date regex after it would strip `(spa)`. A legacy id fetches the numbered id through the normal CSRC path and adds the dated id as a non-primary docidentifier (`06222021-draft` → the CSRC `CSWP 19 ipd`); a translation, dated or numbered, answers an offline record from the table (`NIST CSWP 6(spa)`, the RIS title/authors/year/DOI, `language`/`script` from `Cswp::LANGUAGES`, a `translatedFrom` relation to the original). `normalize` reads `NIST CSWP 6 spa`, `NIST CSWP 6(spa)` and `NIST.CSWP.6.spa` as one key. `Processor#cache_pubid` returns nil (so `Db` hands `get` the String and does not cache) for **every legacy id** and for a translation that pubid does not render back. A legacy answer is the numbered record plus the dated id, and `Db` would store it under the numbered id's row, so a later `NIST CSWP 9` would carry `NIST CSWP 01142020`. pubid reads `04162018ar` as `04162018a`, `6 spa` as `6(spa)`, and fails on `04162018bg`/`02122014pl`. A translation answers only for its own RIS year. Not mapped, on purpose: `02042022-1`…`-5` have no SN and share the title "Cybersecurity White Paper: EO Response", so they still answer not-found. The CSRC `ipd` rows of `27`/`29`/`32` already answer, so the table leaves out their RIS files. A new translation means a new table row.
  - **`#write_file` serializes before it indexes**, so a record that fails to serialize leaves no index row naming a file that was never written. That is how a `Bib::Date` in `Scraper.fetch_dates` hid: `Nist::ItemData` takes `Nist::Date`, and YAML serialization rejects the parent class (the same strictness as the docidentifier note below).
- `ModsParser` — maps MODS XML (via `loc_mods`) to `ItemData`
- `Scraper` — fetches items from GitHub YAML or CSRC JSON
- `PubsExport` — singleton; caches CSRC pubs-export zip with thread-safe daily updates. The cache file is `#datafile`, under `Relaton::Index.config.storage_dir` (default `Dir.home`; the `DATAFILE` constant is only that default).
  - **A read-only file system must not stop a search (relaton-nist#57).** When the cache write fails, `#fetch_data` keeps the downloaded zip in `@buffer`, and `#unzip` reads it with `Zip::File.open_buffer`. In rubyzip 3, `open_buffer` returns the buffer, not the block value, so collect the rows in a local. The cache write goes to a temp file and is renamed into place (`#write_datafile`), so a failed write never leaves a truncated zip that later processes read as fresh. `HitCollection#search` also rescues the local-cache errors in `LOCAL_DATA_ERRORS` from `from_json` (`#from_json_or_empty`), logs a warning, and continues with `from_ga`. Do not widen that list to `SystemCallError`: `Errno::ECONNREFUSED` is one, and a CSRC outage would then answer "not found" from the index, which `Relaton::Db` can cache. Specs assert the warning with `output(...).to_stderr_from_any_process`. A `receive(:warn)` stub on `Util` is never hit: `Kernel#warn` is private, the stub stays private, and the explicit-receiver call goes to `method_missing`.

### FIPS spellings a user cites (metanorma-pdfa#114)

`HitCollection#search_filter` keeps a CSRC hit only when
`hit_pubid.exclude(*parts) == query_pubid`, and every hit and index row is
`NIST FIPS …`. So a FIPS reference is found only when pubid parses it to the
same model, publisher included. With pubid >= 2.0.22 (the gemspec floor) all
three spellings do:

| Reference | Since | Why |
|---|---|---|
| `NIST FIPS 197` | always | canonical |
| `FIPS PUB 197` | pubid 2.0.21 | NIST's printed form, an alias of `NIST FIPS 197` (pubid#697) |
| `FIPS 197` | pubid 2.0.22 | pubid fills the series publisher `NIST` and keeps `publisher_was_parsed: false` (pubid#704) |

On 2.0.21 a bare `FIPS 197` parses with `publisher: nil`, pubid's `==`
compares the publisher, and the lookup answers "Not found". The fix belongs to
pubid: don't add a `FIPS` → `NIST FIPS` string rewrite to
`Bibliography.search`. Since pubid#705 every NIST FIPS identifier renders in
the official face `FIPS PUB <n>`, so a spec that tells these spellings apart
must compare the pubids with `==`; `pubid_of` compares only the printed form.
`hit_collection_spec.rb` ("FIPS spellings") and `spec/relaton/relaton_spec.rb`
cover the three spellings.

### Pubid-backed docidentifier

`Relaton::Nist::Docidentifier` (`docidentifier.rb`, `< Bib::Docidentifier`,
declared flat like the rest of the NIST models) parses its `content` into a
`Pubid::Nist::Identifier` kept in `@pubid`, while the lutaml `content` attribute
stays a plain string for serialization. It implements the base class's abstract
`remove_part!` / `remove_date!` / `to_all_parts!` (plus a NIST `remove_stage!`)
by mutating the pubid graph and re-rendering via `refresh_content!`, so NIST
items no longer raise `NotImplementedError` on the `Bib::ItemData#to_all_parts!`
/ `#remove_date!` paths. It is wired into `item.rb`
(`attribute :docidentifier, Docidentifier, collection: true`) and into
`item_base.rb` (`Nist::ItemBase`, the nested bibitem used inside `Relation`), so
relation cross-reference ids are pubid-backed too — mirroring
`iso/model/item_base.rb` / `iec/model/item_base.rb`. `ModsParser` and `Scraper`
build **every** docid (primary NIST id, DOI, and relation cross-refs) as this
class. Mirrors `lib/relaton/iec/model/docidentifier.rb` and
`lib/relaton/ccsds/model/docidentifier.rb`.

NIST-specific gotchas (why this isn't a straight copy of IEC/CCSDS):

- **Adopt-on-round-trip, not a `type` gate.** A NIST DOI such as
  `NIST.SP.800-162` is itself a valid NIST pubid in dotted MR form whose `:human`
  render is `NIST SP 800-162` — so blindly parsing it would rewrite the DOI.
  `content=` therefore keeps the parsed pubid **only when
  `pubid.to_s(:human) == content`**; otherwise the raw string is preserved.
  A `type == "NIST"` gate looks tempting but breaks: lutaml applies setters in
  attribute-declaration order (`content` before `type`), so on `from_yaml` the
  gate sees `type == nil`, drops the pubid, and the mutators silently no-op on
  YAML-loaded items. The round-trip test is type/order-independent.
- **Uniform collection type.** The `docidentifier` collection is typed
  `Nist::Docidentifier`, and lutaml's **YAML/JSON** serializer strictly rejects a
  parent `Bib::Docidentifier` instance in that slot (`IncorrectModelError`) —
  which would crash the YAML-default `DataFetcher` crawler on nearly every
  DOI-bearing record (XML tolerates it, which is why it hides in XML specs). So
  the DOI is a `Nist::Docidentifier` too (kept raw via the round-trip rule), not
  a `Bib::Docidentifier`.
- **The date lives in the `edition` component.** NIST has no `:date` attribute;
  a year is carried as the edition id (`FIPS 46e1977`) or its trailing
  `additional_text` (`NBS CIRC 11e2.1915`), and the scalar `year`/`edition_year`
  fields are nil on the common parse paths. `remove_date!` clears the scalar
  fields *and* strips a 4-digit-year edition/`additional_text`, while preserving
  numbered editions/revisions (`e2`, `r5`). Dates that ride the `update`
  component (some NBS supplements) are left intact — `update` also encodes
  non-date update codes (`/Upd2`), so stripping it would corrupt identity.
- **The item's `edition` comes from the DOI (relaton-nist#56).**
  `ModsParser#parse_edition` sets `<edition number="N">N</edition>` only for a
  numbered `e<N>` edition in the DOI (`NBS.CIRC.111e2` → 2, `11e2.1915` → 2):
  250 of the 20,392 live MODS records. An `e<year>` edition is a date, and an
  `r<N>` revision is not an edition, so both stay without one. The MODS
  `<edition>` element is prose (`New version`, `Erratum`), never a number. The
  issue's "edition 0 → 1" rule came from the old Crossref feed; it is kept for
  a DOI `e0` (none in the live data). A DOI pubid cannot parse gives no
  edition, not an error.
- **No `(all parts)` marker in `content`.** `content` is live-derived from
  `@pubid`, so `to_all_parts!` freezes the already-stripped rendering into
  `@raw_content` before wrapping `@pubid` in pubid's `AllParts` — matching
  IEC/CCSDS. `#pubid` itself, read directly, now answers `all_parts? ==
  true` and renders WITH pubid's generic "(all parts)" marker.
- **The internal form drops `NIST `/`NBS `** (relaton#49), so
  `docid.to_s(form: :internal)` is `SP 800-113` for `NIST SP 800-113`. The rule
  is the `"NIST"` row of `Bib::Docidentifier::FORM_PUBID`: `@pubid`
  renders with `to_s(with_publisher: false)`. A DOI docid has type `DOI` and is
  unchanged. `to_s` itself is inherited from `Bib::Docidentifier`.

### Serialization Round-Trip Pattern

Models support `from_xml`/`to_xml` and `from_yaml`/`to_yaml`. Tests verify round-trip fidelity by parsing a fixture, re-serializing, and comparing output to input.

### XML Schema Validation

RNG (Relax NG) schemas in `grammars/` validate XML output. Tests use the `jing` gem:
```ruby
schema = Jing.new("grammars/relaton-nist-compile.rng")
errors = schema.validate(file)
```
`relaton-nist-compile.rng` is the top-level schema that includes `relaton-nist.rng` and `basicdoc.rng`.

### HTTP Recording

Tests use VCR with WebMock. Cassettes are stored in `spec/vcr_cassettes/` and
`spec/support/vcr.rb` sets `record: :once` with `re_record_interval: nil`, so a
cassette replays as committed and never re-records by itself (relaton#360).

**When you re-record deliberately:** the NIST GitHub source data can drift (an
author renamed, a `loc.gov` `identifier` dropped), so the round-tripped XML no
longer matches the on-disk `spec/fixtures/*.xml` fixtures; and an upstream that
throttles the recorder records a bad response. Delete the stale cassette, run
the spec, and, for the integration fixtures that compare full XML (`get.xml`,
`hit.xml`, `hit_bibitem.xml`), regenerate them (delete → the spec rewrites them
via `File.write … unless File.exist?`) and read the diff.

### Test Data Stubbing

Tests pre-load both the NIST index and CSRC pubs-export data from local fixtures in `before(:suite)` (see `spec/support/webmock.rb`), avoiding all HTTP requests for these data sources. VCR is configured to ignore both `index-v2.zip` and `pubs-export` requests (`spec/support/vcr.rb`).

The gem consumes the **index-v2** index (`INDEXFILE = "index-v2"`): each row's `:id` is a `Pubid::Nist::Identifier` hash (lean `to_hash` form), so `HitCollection#from_ga` narrows candidates by number via binary search before the substring block filter, and stringifies `row[:id].to_s` at the Hit boundary. `spec/fixtures/index-v2.zip` is required for the suite to run (`rake spec:update_index` downloads it from `relaton-data-nist/v2`).

- **Index**: The YAML inside `spec/fixtures/index-v2.zip` is written to a temp file and loaded through `Relaton::Index::Type.new(:nist, file:, pubid_class: ::Pubid::Nist::Identifier)`; calling `type.index` forces the offline read + `pubid_class` deserialization (and sort) before net is blocked. The instance is injected into `Relaton::Index.pool`, with `actual?` overridden to match only the remote (`url:`) lookup so the producer-side `find_or_create(:nist, file:, pubid_class:)` still gets a fresh instance. Run `rake spec:update_index` to refresh.
- **PubsExport**: The `PubsExport` singleton's `@data` is set directly from `spec/fixtures/pubs-export.zip`. Run `rake spec:update_pubs_export` to refresh.

To apply the index stubbing pattern to other relaton gems:

1. Add a `spec:update_index` rake task (downloads `index-v2.zip` from the gem's GitHub data repo)
2. Run `rake spec:update_index` to create `spec/fixtures/index-v2.zip`
3. In `spec/support/webmock.rb`: extract the zip's YAML, write it to a temp file, create a `Type` with the flavor's `pubid_class`, call `type.index` to deserialize + sort, override `actual?` to match the remote `url:` lookup, and inject into `Relaton::Index.pool`
4. In `spec/support/vcr.rb`: add `ignore_request` for `index-v2.zip`
5. Remove any `allow_any_instance_of(Relaton::Index::Type)` workarounds from specs

## Key Dependencies

- `relaton-bib` — base bibliographic models and shared mixins
- `relaton-core` — base classes for Processor, HitCollection, Hit, DataFetcher
- `loc_mods` — MODS (Metadata Object Description Schema) XML parsing
- `pubid` — NIST publication ID parsing
- `relaton-index` — index/search utilities
- `faraday` + `moxml` — HTTP fetching for data sources

## Code Style

RuboCop config inherits from the Ribose OSS style guide. Target Ruby version is 3.1.
