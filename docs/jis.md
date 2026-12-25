# jis — architecture notes

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

relaton-jis is a Ruby gem that retrieves Japanese Industrial Standards (JIS) metadata from webdesk.jsa.or.jp and models them as Relaton bibliographic items with XML/YAML serialization and RelaxNG schema validation.

## Commands

- `bundle exec rake spec` — run all tests
- `bundle exec rspec spec/relaton/jis/item_spec.rb` — run a single test file
- `bundle exec rspec spec/relaton/jis/item_spec.rb:15` — run a single test by line number
- `bundle exec rake rubocop` — lint
- `bundle exec rake` — default task (runs specs)

## Architecture

The gem is currently on the `lutaml-integration` branch, a major refactoring from the old `RelatonJis::` namespace to `Relaton::Jis::` using lutaml-model for data modeling.

### Class Hierarchy

All classes live under `lib/relaton/jis/`:

- **`Item`** (extends `Iso::Item`) — core bibliographic item; defines the `Ext` attribute for JIS extensions; uses model `Bib::ItemData`
- **`Bibitem`** (extends `Item`, includes `Bib::BibitemShared`) — XML bibitem serialization
- **`Bibdata`** (extends `Item`, includes `Bib::BibdataShared`) — XML bibdata wrapper
- **`Ext`** (extends `Iso::Ext`) — JIS-specific extension data (schema_version, doctype)
- **`Docidentifier`** (extends `Bib::Docidentifier`) — `#pubid` parses `content` with `Pubid::Jis::Identifier` on first use (lazy, memoized, soft: nil if it does not parse). The mutators change the pubid and render it back; there is no regex. `remove_part!` clears every part level (`JIS C 0364-2-21` → `JIS C 0364`), `remove_date!` clears the year and the reaffirmation `R`, and on a supplement both act on the base — the supplement keeps its own year, because pubid renders a year-less supplement as `…/AMD 1:`. `to_all_parts!` wraps `@pubid` in pubid's `AllParts` (so `#pubid.all_parts?` reads true) but writes `content`'s own marker ` (all parts)` from the pre-wrap rendering, not pubid's `（規格群）` (which is what `#pubid.to_s`, read directly, would print). The `JIS ` publisher is rendered only if the source has it (`TR Z 0010:2008` stays without it); everything else is the pubid canonical spelling (`AMENDMENT 1` → `AMD 1`).
- **`Doctype`** (extends `Bib::Doctype`) — allowed types: `japanese-industrial-standard`, `technical-report`, `technical-specification`, `amendment`
- **`Scraper`** — scrapes individual JIS document pages from webdesk.jsa.or.jp; returns `Bib::ItemData`; editorial group is modeled as a contributor with `Bib::Subdivision` (not `EditorialGroup`)
- **`DataFetcher`** (extends `Core::DataFetcher`) — bulk-fetches all JIS documents via threaded scraping; implements `to_yaml`/`to_xml`/`to_bibxml` for serialization dispatch; loaded on-demand via `require "relaton/jis/data_fetcher"`
- **`Processor`** (extends `Core::Processor`) — Relaton processor registration; provides `get`, `fetch_data`, `from_xml`, `from_yaml`, `grammar_hash`; prefix `JIS`, defaultprefix `^(JIS|TR)\s`
- **`Util`** (includes `Relaton::Bib::Util`) — logging with PROGNAME "relaton-jis"

### Key Dependencies

- **relaton-iso / relaton-bib** — parent bibliographic item models this gem extends
- **lutaml-model** — DSL for `attribute` definitions and serialization
- **moxml** / **faraday** — web scraping from JSA website

### Serialization & Validation

- YAML and XML round-trip serialization via lutaml-model
- RelaxNG grammars in `grammars/` validate XML output; `relaton-jis.rng` defines JIS-specific elements (DocumentType, structuredidentifier, stagename)
- Tests validate XML against these grammars using ruby-jing

### The Webdesk page contract (`DataFetcher`)

A crawl reads two lists, in `LISTS` order: the JIS search, then the JWES group
list (`W11S0260/getSearchAllListByLink?dantai_cd=JWES`, the WES standards).
Webdesk keeps **one open list per session**, and three properties of the site
shape the fetcher:

- **The session is the `PHPSESSID` cookie** the answer that opens a list sets
  (`W11M0270/index` for the JIS search, the group link for JWES). The list page
  `W11M0070/index` and its `getAddList` paging are read from that session, and
  `getAddList` ignores its `search_type`. `Core::HttpAgent` keeps no cookie jar,
  so `#keep_session` carries the cookie by hand from every opening answer; a
  refresh that sets no new cookie stays in the session it has. A request that
  names no session is a *new* session: the list page comes back empty
  (`var count = 0`, no documents, no paging button) and `getAddList` pages
  another list. That is what reddened every crawl on 2026-12-24 (relaton#927) —
  Mechanize's cookie jar had carried the session until it was replaced.
- **A session expires, so a long crawl re-opens its list.** `#initial_post`
  opens the *current* list again when the last opening is 10 minutes old, which
  is also where the session cookie is renewed.
- **Two page shapes state the paging.** The first page of a list carries
  `#btnPaging`, `var count = N;` (the document count) and `input#offset` (the
  offset of the page after it); every `getAddList` page carries
  `("offset").value = 'N'`. A page that states neither is not a list page, and
  `#parse_offset` raises `Relaton::Jis::Error` naming the list.

`relaton-data-jis` crawls with `prune: true`, so an incomplete crawl must fail
rather than publish: a list that does not open, a page that does not come after
5 tries (`#get_next_page`) and a page that states no next offset each raise
`Relaton::Jis::Error` before the prune, and a document that did not fetch makes
`#prune_unwritten` delete nothing for that run.

## Test Patterns

- **Round-trip tests**: YAML → Object → YAML and XML → Object → XML (fixtures in `spec/fixtures/`)
- **Schema validation**: Jing validates generated XML against RelaxNG grammars
- **HTTP mocking**: VCR cassettes (`spec/vcr_cassettes/`) record external HTTP interactions; WebMock disables real network calls in tests

## Code Conventions

- All files use `# frozen_string_literal: true`
- Linting follows [Ribose OSS style](https://github.com/riboseinc/oss-guides); target Ruby 3.1
- Ruby >= 3.1.0 required

## Testing

- **Index fixture:** `spec/fixtures/index-v2.zip` (the pubid-based `index-v2`) is deserialized via `Pubid::Jis::Identifier` and pre-loaded into the `Relaton::Index` pool in `before(:suite)` (configured in `spec/support/webmock.rb`). No rake task refreshes it: download `index-v2.zip` from the `v2` branch of relaton-data-jis into `spec/jis/fixtures/`.
- **Lookup path:** `Bibliography.get`/`search` parse the reference with `pubid`. An unrecognized reference raises `Pubid::Errors::ParseError`; do not rescue it to nil. `HitCollection` takes the candidates that share the base series and number from `index-v2` (a supplement is filed under its base number). `Hit#matches?` is `Pubid::Identifier#matches?` with `ignore: %i[year reaffirmed]` (plus `:parts` for all parts), so the base document of a supplement, its parts, and the `SYMBOL` are compared. The reaffirmation mark `R` goes with the year, because `exclude(:year)` keeps it. For a dated reference, `find_by_year` picks the exact printed id first, then the same id without `R`. Two pubid gaps shape this code. `Pubid::Jis::Identifier#==` does not compare the class (`JIS TR X 0014:1999 == JIS X 0014:1999`), so `Hit#matches?` checks `instance_of?`. `SupplementIdentifier#==` ignores `symbol` and `reaffirmed`, so the exact printed id comes first. Before this rule, 301 of the 21,496 published ids resolved to a different record; `hit_collection_spec.rb` holds one example for each shape. The `DataFetcher` writes `index-v2` only. relaton-data-jis rebuilds the legacy string `index-v1` from `data/` in its own crawler, because the released `relaton-jis` gem still reads `index-v1.zip` from the `v2` branch.
- **pubid dependency:** the gemspec requires `pubid ~> 2.0.25`. 2.0.25 is the first release that parses all 104 WES ids: the English edition (`WES 1112(E):2022`), `WES TR` and `WES TS` (pubid#716). On an older pubid, the crawl leaves those 14 ids out of `index-v2`; `data_fetcher_spec.rb` parses each one. Override to a local checkout with `bundle config set local.pubid /path/to/pubid`.
