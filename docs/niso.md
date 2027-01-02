# NISO

`Relaton::Niso` is the National Information Standards Organization flavor.
It owns the `NISO` prefix and its own Crossref dataset; it is independent of
`Relaton::Ansi`. Joint `ANSI/NISO …` designations parse as `Pubid::Ansi`
(the printed designation is an ANSI identifier), route to ANSI, and reach
this flavor through ANSI's co-publisher fall-through.

## Where the data comes from

NISO deposits each publication with a DOI at Crossref under prefix `10.3789`
(type `standard`). There are 86 deposits: the NISO Recommended Practice
series (`NISO RP-30-2020`, the year-first 2005-2006 series `NISO RP-2005-02`),
technical reports (`NISO TR-…`), and the joint `ANSI/NISO Z39…` designations
(including affirmation/supersession marks such as `(R2010)` and `(S2014)`).

Crossref's text search does not find a publication by its designation, so the
flavor is index-based, following the SAE/EU pattern:

- **Producer** — `Relaton::Fetch::Fetchers::Niso` in `relaton-fetch` (`relaton-fetch niso`) walks
  `api.crossref.org/prefixes/10.3789/works?filter=type:standard` with the
  deep-paging cursor (1000 a request, one request a second through
  `Core::Pacer`; 429/5xx and transport errors retried with back-off, five
  attempts, then `RequestError`, because a partial crawl would publish a
  partial index). Each work's designation comes from `Designation`: the DOI
  suffix for the NISO RP/TR series (a Crossref title may omit the RP number),
  and the title's leading designation for a joint ANSI/NISO record (which
  carries co-publishers and affirmation marks the DOI normalizes away). The
  record goes through `Relaton::Doi::Parser`; the designation becomes its
  **primary** docidentifier (type `NISO` or `ANSI/NISO`), the DOI stays beside
  it, and `ext` gets doctype `standard`, flavor `niso`. Only factual
  bibliographic metadata is copied (no abstract), and `fetched` is cleared:
  a data file carries no fetch date, or every daily crawl would rewrite every
  file. `Bibliography#fetch_doc` sets it when it reads a document.
- **Consumer** — `Bibliography.get` reads the `relaton-data-niso` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

The index holds both `Pubid::Niso` rows (RP/TR) and `Pubid::Ansi` rows
(ANSI/NISO); `Pubid::Identifier.from_hash` deserializes both, so the flavor
publishes one `index-v2`.

## Routing and lookups

- A `NISO …` reference parses as `Pubid::Niso` and routes to this flavor by
  its exact parse.
- `ANSI/NISO …` parses as `Pubid::Ansi`, routes to ANSI, and falls through to
  this flavor as its co-publisher. `Processor#cache_pubid` (and the shared
  `Bibliography#parse_ref`) read the ANSI-led form as `Pubid::Ansi` for the
  co-publisher lookup, so the same NISO record answers both leads.
- `Index::Type#search` narrows to the root-number bucket and uses pubid's
  subset match: an undated reference answers the newest publication year, and
  a year argument or a dated reference selects that edition. An affirmation
  mark names a different record, while an undated joint reference matches its
  affirmed edition.

## Files

- `lib/relaton/niso/processor.rb` — `:relaton_niso`, prefix `NISO`,
  dataset `niso-crossref`, cache pubid `Pubid::Niso` (plus ANSI/NISO joint).
- `lib/relaton/niso/bibliography.rb` — index lookup and document fetch.
- Crossref producer: `relaton-fetch` `lib/relaton-fetch/fetchers/niso.rb`.
- `lib/relaton/niso/designation.rb` — DOI/title → printed designation.
- `spec/niso/` — self-contained suite; fixtures are Crossref pages and the
  DataFetcher's output over them.
