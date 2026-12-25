# doi — architecture notes

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

relaton-doi is a Ruby gem that fetches bibliographic metadata via DOI identifiers from the Crossref and DataCite APIs and converts them into Relaton bibliographic objects. It detects DOI patterns to produce flavor-specific items (NIST, IETF, BIPM, IEEE) or generic `Bib::ItemData`.

## Common Commands

```bash
bundle exec rake spec          # Run all tests (default rake task)
bundle exec rspec spec/relaton/doi/parser_spec.rb  # Run a single spec file
bundle exec rspec spec/relaton/doi/parser_spec.rb:224  # Run a single example by line
rubocop                        # Lint
rubocop -a                     # Lint with auto-correct
```

## Architecture

**Namespace:** `Relaton::Doi` (migrated from legacy `RelatonDoi`).

**Core flow:** `Doi.get(doi)` → `RegistrationAgency.lookup` (doi.org) →
`Crossref.get(doi)` → api.crossref.org → `Parser.parse(json_hash)` → flavor-specific `ItemData`, or
`Datacite.get(doi)` → api.datacite.org → `DataciteParser.parse(attributes)` → `Bib::ItemData`.
See **Registration agency** below.

Key classes in `lib/relaton/doi/`:

- **`Relaton::Doi.get`** (`lib/relaton/doi.rb`) — the entry point `Processor#get`
  calls; it picks the agency. `Relaton::Doi.doi_of` reduces a DOI to its bare form
  (`Crossref.doi_of` delegates to it).
- **`Relaton::Doi::Key`** (`lib/relaton/doi/key.rb`) — the key the shared remote
  cache holds a DOI under (`doi:<doi>`, lower-cased), mirrored from the server's
  `canonicalizeRemoteKey` (`relaton-api-js`, `src/remote/keys.ts`). It folds
  `doi:10.1002/…`, `https://doi.org/10.1002/…`, `http://dx.doi.org/10.1002/…` and
  the bare `10.1002/…` into one key, cuts a URL's query/fragment and a
  directory-style trailing slash, and answers nil for what is not a DOI at all.
  `Processor#remote_key` hands it to the API tier; it is **not** the local cache
  key, which stays `Pubid::Doi`'s (see **API tier** below). `doi_of` it is not
  either: `Doi.doi_of` gives the identifier the agency APIs take, in the case it
  was printed in.
- **`RegistrationAgency`**, **`Datacite`**, **`DataciteParser`**, **`Http`** — see
  **Registration agency** below.
- **`Crossref`** — module with `get(doi)` and `get_by_id(id)`. `get` takes a
  String or a parsed `Pubid::Doi::Identifier`; `doi_of` reduces either to the
  bare `prefix/suffix` the API takes. It strips a `doi:` scheme in any case
  and a `doi.org` URL, because `Relaton::Db` keys all of those as one DOI — a
  form this method did not read would get a miss cached for the others. Uses the shared HTTP agent (`Relaton::Core::HttpAgent` with a custom `USER_AGENT`). `get_by_id` retries twice, backing off by `x-rate-limit-interval * n`, then raises `Relaton::RequestError`; only a 404 returns nil.
- **`Parser`** — largest file (~827 lines). Converts Crossref JSON hashes to Relaton objects. Factory method `parse(src)` delegates to `create_bibitem` which picks the right ItemData class based on DOI pattern (`/nist/` → `Nist::ItemData`, `/rfc\d+/` → `Ietf::ItemData`, etc.). Contains ~30 `parse_*` helper methods for individual bibliographic fields.
- **`Processor`** — `Relaton::Processor` subclass for the Relaton registry system. Entry point for `get`, `from_xml`, `hash_to_bib`.
- **`Util`** — logging utility, extends `Relaton::Bib::Util` with `PROGNAME = "relaton-doi"`.

## API tier (relaton#910)

`Relaton::Db` asks api.relaton.org for a DOI **before** this flavor's own
fetches (`local cache → API → flavor`, `docs/db.md`), because a cold DOI fetch
is the expensive one: the registration-agency lookup, the record, and the
enrichment lookups of relaton#907 (publisher location, parent item, one batched
relation-title request) — several Crossref requests, any of which a rate limit
can answer with a 429. A shared entry that is already warm answers with none of
them.

- **The key is agreed with the server.** `Processor#remote_key` answers
  `Relaton::Doi::Key.key(ref)`, the mirror of the API's
  `canonicalizeRemoteKey`: `doi:<lower-cased DOI>`, one entry for the `doi:`
  scheme in any case, the `doi.org` / `dx.doi.org` URLs and the bare form.
  `Db#fetch` routes only the `doi:`-prefixed spellings (the flavor's default
  prefix is `^doi:`); the URL and bare forms are `Doi.get`'s own, which
  `Doi.doi_of` folds.
- **The local cache key is unchanged.** `Pubid::Doi` still keys the local row,
  in the case the reference was printed in, and a document fetched through one
  spelling is served to the others from the local store. The remote key names
  the shared entry only.
- **An API miss costs nothing here.** A 404 (with or without the API's
  `X-Relaton-Cache: negative`), a 503, a transport failure, or a body
  `Bib::Item.from_yaml` cannot read all answer nil, and the fetch continues at
  `RegistrationAgency.lookup` exactly as before — including the enrichment
  resilience of relaton#907, which stays the fallback path.
- **`use_api: false`, `RELATON_USE_API=0`, `--no-api` and offline mode** bypass
  the tier, and offline mode still reads what an API answer wrote
  (`docs/db.md`).

## Registration agency (relaton#577, relaton-doi#20)

Each DOI is registered with one agency, and only that agency's API holds its
metadata. A DataCite DOI (ResearchGate `10.13140/…`, Zenodo `10.5281/…`, most
data repositories) is a 404 at Crossref, so `relaton fetch
"doi:10.13140/RG.2.1.4576.8809"` answered "not found" while doi.org resolved it.

`Relaton::Doi.get` first asks `https://doi.org/ra/<doi>` (`RegistrationAgency.lookup`),
which answers `[{"DOI": …, "RA": "Crossref"}]`, `"RA": "DataCite"`, another agency
(mEDRA, JaLC, KISTI, …), or `"status": "DOI does not exist"` / `"Invalid DOI"`:

- `Crossref` → `Crossref.get` (unchanged; SAE and other callers still use it directly).
- `DataCite` → `Datacite.get` → `GET api.datacite.org/dois/<doi>` (public, no key).
- no agency → log "Not found: doi.org has no registration agency …", nil.
- another agency → log "… is not supported", nil.

The lookup costs one request per uncached fetch. **It must fail loud:** `Http.get_json`
(used by the lookup and by DataCite) answers nil only on a 404, retries twice with a
1-second floor (`Retry-After` when sent), then raises `Relaton::RequestError`.
A non-JSON 200 (a proxy error page), a TLS or a connection failure counts as a
transport failure (`Http::NETWORK_ERRORS`). Never
fall back to Crossref when doi.org does not answer — a DataCite DOI would then be
cached as not found.

`DataciteParser` maps DataCite Metadata Schema 4 to a generic `Bib::ItemData`:
`types.resourceTypeGeneral` (then `types.bibtex`) → item type, default `misc`;
titles (`Subtitle` → subtitle, `lang`); the DOI as the primary docidentifier
(DataCite stores it lower-case); `Issued`/`Created`/`Updated` dates, else
`publicationYear` as `issued` (a range `a/b` → `from`/`to`; a free-text date such
as `Spring 2019` is skipped, never raised); creators → authors (`Personal`/`Organizational`, an
untyped `Family, Given` is a person; ORCID from `nameIdentifiers`; an affiliation
may be a String or a Hash; a creator with no name is skipped); contributors by
`CONTRIBUTOR_ROLES` (Editor → editor, Distributor → distributor, Sponsor → enabler,
RightsHolder → owner) — the other types are left out, since an author role would
make a citation name a HostingInstitution as an author; the publisher
(String or `{name:}`, minus DataCite's `(:unav)`-style placeholders); `Abstract`
descriptions; `url` → `src` source; DOI `relatedIdentifiers` → relations
(`RELATION_TYPES`, else `related` with the DataCite type as the description).

## Test Setup

- **RSpec** with `expect` syntax only (monkey patching disabled)
- **VCR** cassettes in `spec/vcr_cassettes/` record Crossref HTTP responses and are never auto-rerecorded (see root `CLAUDE.md`). Because Crossref rate-limits, **re-record this suite alone** — under parallel `rake spec` it answers 429 and the empty body gets recorded as if it were data.
- **XML fixtures** in `spec/fixtures/` — expected output XML files. The `read_fixture` helper auto-substitutes today's date into `<fetched>` tags.
- **canon** gem for XML comparison in integration tests
- Integration tests in `spec/relaton/doi_spec.rb` cover 40+ document types via VCR cassettes
- Unit tests in `spec/relaton/doi/parser_spec.rb` test Parser methods directly with hash inputs

## Rate limiting

Crossref advertises `X-Rate-Limit-Limit: 10` / `X-Rate-Limit-Interval: 1s` and
`X-Concurrency-Limit: 3`. Both request paths honour that and **fail loud rather
than degrade**:

- `Parser#fetch_crossref` handles `429` *before* its generic 4xx→nil return,
  sleeping `retry_delay * attempt` (`Retry-After`, else `X-Rate-Limit-Interval`,
  else a 1s floor) with the **sleep itself** clamped to `MAX_RETRY_DELAY`, for up
  to `MAX_RETRIES` attempts, then raising `Relaton::RequestError`. Only the
  numeric form of `Retry-After` is used — RFC 9110 also permits an HTTP-date, and
  scanning digits out of a date would yield the day-of-month.
- `Crossref.get_by_id` retries twice with `Crossref.backoff`, then raises; only a
  404 returns nil.

Both apply a **1-second floor**, because a throttled response may carry no
rate-limit headers at all (the 429s observed here had only
`Date`/`Content-Length`/`Connection`). Treating a missing header as `0` would
retry with no delay — hammering the endpoint that just asked us to slow down.

**A throttle must never collapse into "not found."** `fetch_crossref`'s callers
(`#parent_item`, `#fetch_location`) read nil as "this record has no parent /
no location", so a 429 returning nil silently produced an *incomplete* item —
e.g. a book chapter with none of its editors — instead of an error. That is also
how 429s ended up baked into cassettes as if they were data; see the cassette
notes in the root `CLAUDE.md`.

## Key Constants in Parser

- `TYPES` — maps 23 Crossref document types to Relaton types (e.g., `"book-chapter"` → `"inbook"`)
- `REALATION_TYPES` — maps 37 Crossref relation types to Relaton relation types
- `COUNTRIES` — `%w[USA]`, used by `parse_place` to distinguish country vs region

## Crossref markup

Crossref returns abstracts and titles as JATS, and it sometimes encodes that markup as HTML
entities. `Parser#normalize_markup` decodes the entities; `create_title`, `parse_abstract`,
`parse_series`, `included_in_relation` and `create_org` all route through it, so an
affiliation name no longer goes out double escaped (`AT&amp;T` instead of `AT&T`).

**It decodes only content that holds no markup of its own** (`TAG_RE`), and it passes `nil`
through. Crossref escapes an ampersand and a literal angle bracket *inside* real markup, so
an unconditional decode — which is what upstream relaton-doi#26 does — turns
`<jats:p>Smith &amp; Jones</jats:p>` into markup that no longer parses. The sanitizer then
gives up on it and an unescapable string reaches the output: metanorma-pdfa#99 again, on the
far more common input. A `nil` reaches `create_org` from a funder entry carrying only a DOI
and from an affiliation carrying only a ROR id, and `CGI.unescapeHTML(nil)` raises
`TypeError`, which aborted the whole fetch.

The JATS also carries a `jats:` prefix on the elements and sometimes an `xlink:` prefix on an
attribute, which Relaton never declares. **Removing those prefixes is not this flavor's job**
— `Relaton::Bib::Sanitizer` runs on every `Bib::Title` and `Bib::Abstract` assignment and
declares each undeclared prefix so the markup parses and maps to the basicdoc set. Upstream
relaton-doi (relaton-doi#26) carries its own `drop_namespaces` only because that sanitizer fix
is not in a released relaton-bib; here both ship in one gem, so this flavor keeps the entity
decode alone. Do not add a second prefix-stripping layer. The unit specs in
`spec/doi/relaton/doi/parser_spec.rb` pin the behaviour, not the layer, so they hold either way.

`spec/doi/relaton/doi_spec.rb`'s shared `"fetch document"` example asserts
`Nokogiri::XML(xml).errors` is empty. That is the property relaton-render requires
(metanorma-pdfa#99), and it guards every integration example.
