# AMCA

`Relaton::Amca` is the AMCA (Air Movement and Control Association
International) flavor. It owns the `AMCA` prefix and the joint `ANSI/AMCA` form
its ANSI-approved standards print with, which `Pubid::Amca.prefixes` states. It
is one of the five BSI-resold publishers the gem carries as native flavors
(relaton/relaton#951).

## Where the data comes from

AMCA publishes its catalogue as its own **sitemap**:
`https://www.amca.org/sitemap.xml` lists 46 documents under
`/publish/publications-and-standards/` at the 2026-12-27 count — the standards
(`AMCA Standard 803-26`), the ANSI-approved standards (`ANSI/AMCA Standard
208-18`), the 99-series standards handbook, and the application manuals and
program documents it publishes as publications (`AMCA Publication 200-95
(R2011)`). There is no Crossref source: AMCA deposits no DOIs.

Each document's own page states everything a record needs in one heading and
its page description:

```html
<h1>ANSI/AMCA Standard 208-18  | Calculation of the Fan Energy Index</h1>
<meta name="description" content="This standard defines the calculation method …">
```

- **Producer** — relaton-fetch's `amca` adapter walks the sitemap at one
  request a second, reads each document page, and maps the page heading
  through `Relaton::Amca::Designation.heading` and
  `Relaton::Amca::Parser`. The designation is the primary docidentifier (type
  `AMCA`), in the canonical form the grammar renders, and `ext` gets the series
  as doctype and flavor `amca`.
- **Consumer** — `Bibliography.get` reads the `relaton-data-amca` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## The designation

The page heading is the designation and the title joined by a bar; the split is
`Designation.heading`. `Pubid::Amca` reads the designation whole — the ANSI
co-publisher's token, the series (`Standard`, `Publication`) and the year —
and renders the canonical form the index row keys on:

| printed | canonical | `_type` | `ext/doctype` |
|---|---|---|---|
| `ANSI/AMCA Standard 208-18` | as printed | `standard` | `standard` |
| `AMCA Standard 803-26` | as printed | `standard` | `standard` |
| `AMCA Publication 200-95 (R2011)` | as printed | `publication` | `publication` |

The edition year is the two-digit year the designation ends with (`208-18` is
the 2018 edition, `303-79` the 1979 one), expanded to four digits: a year above
the current one is the 1900s.

A designation the grammar cannot read is data: the record is written with the
page's printed form and left out of `index-v2`.

## Stage, dates, language

`status/stage` is `reaffirmed` when the designation carries a `(R<year>)`
reaffirmation, and `published` otherwise — AMCA's pages carry no withdrawn
marker.

`date` is `published <year>`, the edition year the designation states: AMCA
publishes an edition as its year and names no day.

The publisher is the flavor's own record — `Air Movement and Control
Association International, Inc.`, abbreviation `AMCA`, identifier `uri
https://www.amca.org/`. The document's `source` is its own page. No abstract is
copied: the page description is a summary of the standard rather than a
bibliographic field, and a daily crawl must leave an unchanged record byte for
byte.

## Files

- `lib/relaton/amca/processor.rb` — `:relaton_amca`, prefix `AMCA`, dataset
  `amca-catalogue`, cache pubid `Pubid::Amca`.
- `lib/relaton/amca/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/amca/designation.rb` — page heading → designation, canonical
  form, year, doctype, stage.
- `lib/relaton/amca/parser.rb` — document page entry → `Relaton::Amca::ItemData`.
- `spec/amca/` — self-contained suite; the fixtures are real document pages
  and the records the parser builds from them.
