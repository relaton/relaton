# ASTM

`Relaton::Astm` is the ASTM International flavor. It owns the `ASTM` prefix and
the Crossref prefix `10.1520` dataset, and it is one of the five
BSI-resold publishers the gem carries as native flavors (relaton/relaton#951):
BSI's storefront resells about 38k ASTM designations, and those rows belong to
this flavor's own dataset rather than to a BSI one.

## Where the data comes from

ASTM deposits every standard with a DOI at Crossref under prefix `10.1520`:
110,620 works of type `standard` at the 2026-12-26 count. A deposit carries the
title, the ISBN/ISSN, the author and committee contributors, the approval date
and the relations — but **no designation in its title** and **no publication
date** (`issued` is empty). The designation is the DOI:
`10.1520/f0136-11` is `ASTM F0136-11`.

That is why the Crossref deposit is the documented source rather than the
storefront: `store.astm.org` is a Magento instance whose `robots.txt` answers
`Crawl-delay: 5` and disallows `/catalog/`, and its public catalogue is the
GraphQL endpoint behind that. The deposit is the form the publisher maintains
as data, and it needs no credential.

- **Producer** — relaton-fetch's `astm` adapter walks
  `api.crossref.org/prefixes/10.1520/works?filter=type:standard` with the
  deep-paging cursor, one request a second, and maps each work through
  `Relaton::Astm::Parser`. The designation becomes the **primary**
  docidentifier (type `ASTM`), the DOI and the ISBN stay beside it, and `ext`
  gets the document class ASTM states at the head of the title (`guide` for a
  `Guide for …`, `technical-report` for a technical or research report,
  `standard` for everything else — a test method, a specification, a practice,
  a classification, terminology) and flavor `astm`. Only factual bibliographic
  metadata is copied (no abstract) and `fetched` is cleared: a data file
  carries no fetch date, or every daily crawl would rewrite every file.
  `Bibliography#fetch_doc` sets it when it reads a document.
- **Consumer** — `Bibliography.get` reads the `relaton-data-astm` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

### The designation shapes, and the DOI-suffix decoding

`Designation.from_doi` reads the printed designation off the DOI suffix. The
suffix is an encoding of the designation, not always the printed face: it
upper-cases, turns the underscore of a dual designation back into its slash
(`e2076_e2076m-10` is `ASTM E2076/E2076M-10`), and decodes the spellings the
deposit glues or abbreviates (relaton-data-astm#1):

| shape | DOI suffix | printed designation |
|---|---|---|
| glued dual unit | `a441a441m-85` | `ASTM A441/A441M-85` |
| dual unit missing M | `a0199_a0199` | `ASTM A0199/A0199M` |
| glued joint publisher | `isoastm51026-15`, `ansiastmiso55000-24`, `naceastmg0031-12`, `iec_astm62885.6-18` | `ASTM ISO/ASTM 51026-15`, `ASTM ANSI/ASTM/ISO 55000-24`, `ASTM NACE/ASTM G0031-12`, `ASTM IEC/ASTM 62885-6-18` |
| reapproval spellings | `a0695-90b95e01`, `b0567-98r09a` | `ASTM A0695-90B(1995)E01`, `ASTM B0567-98(2009A)` |

The same folds live in `Pubid::Astm::Identifier.preparse` for the legacy
strings already written to `relaton-data-astm`, so a record indexed before the
producer fix parses too; the R-series publications (`ASTM R0028`) are read by
the grammar as ASTM designations. Two deposits are not designations and are
**skipped** in `from_doi`: a ballot/editorial duplicate DOI (`…-E010114`,
which repeats a standard's existing record) and the e-book chapter scheme
(`MNLDS67D2016FM`, the DS67D handbook's front matter — also in
`Relaton::Astm.index_exceptions`, so the machine index leaves the stored
record out silently). A designation the grammar still cannot read is **data,
not a failure**: the record is written and its row is left out of `index-v2`.
`Designation#year` still reads the edition year off the printed form, so an
unindexed record is dated correctly.

## Dates, stage and contributors

- The edition year is the designation's (`published`), since the deposit states
  none. The deposit's `approved` date — the reaffirmation or reapproval — is
  kept beside it, so `ASTM D6973-14R24` carries `published 2014` and
  `approved 2024-10-01`.
- `status/stage` is `reaffirmed` for a designation that carries a
  reaffirmation year and `published` otherwise: the deposit holds no withdrawn
  or superseded marker.
- The publisher is the flavor's own record — `ASTM International`,
  abbreviation `ASTM`, identifier `uri https://www.astm.org/` — and Crossref's
  own publisher contributor is dropped so the publisher is stated once. The
  committee the deposit names as author (`D02 Committee`) and the authorizer
  stay as the deposit has them.

## Routing and lookups

- An `ASTM …` reference parses as `Pubid::Astm` and routes to this flavor by
  its exact parse; `Processor#cache_pubid` hands `Db` the same parse, which is
  the cache key.
- A joint `ANSI/ASTM …` designation parses as `Pubid::Ansi`, routes to ANSI,
  and reaches this flavor through ANSI's co-publisher fall-through.
- `Index::Type#search` narrows to the root-number bucket and uses pubid's
  subset match: an undated reference answers the newest edition
  (`ASTM A0964/A0964M` is the 2023 edition) and a dated one selects its own.
  The index is read with `pubid_class: ::Pubid::Astm::Identifier` — every row
  is an ASTM identifier, unlike NISO's mixed rows.

## Files

- `lib/relaton/astm/processor.rb` — `:relaton_astm`, prefix `ASTM`, dataset
  `astm-crossref`, cache pubid `Pubid::Astm`.
- `lib/relaton/astm/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/astm/designation.rb` — DOI suffix → printed designation, year,
  stage.
- `lib/relaton/astm/parser.rb` — Crossref work → `Relaton::Astm::ItemData`.
- `spec/astm/` — self-contained suite; the fixtures are six real Crossref
  deposits, one per designation shape, and the records the parser builds from
  them.
