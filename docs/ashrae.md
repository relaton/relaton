# ASHRAE

`Relaton::Ashrae` is the ASHRAE (American Society of Heating, Refrigerating and
Air-Conditioning Engineers) flavor. It owns the `ASHRAE` prefix and the joint
`ANSI/ASHRAE` form its ANSI-approved standards print with, which
`Pubid::Ashrae.prefixes` states. It is one of the five BSI-resold publishers
the gem carries as native flavors (relaton/relaton#951).

## Where the data comes from — none a crawler can read

**ASHRAE publish no catalogue a crawler can read** (all probed 2026-12-27):

* `www.ashrae.org` answers every request — the standards index, the
  guidelines page, `sitemap.xml`, a document page — with `403` and a
  Cloudflare JS bot challenge; `standards.ashrae.org` does the same. The
  challenge was not bypassed.
* ASHRAE's Crossref prefix `10.63044` holds journal and conference papers and
  **no** work of type `standard`, so there is no Crossref fallback either.
* `technologyportal.ashrae.org` answers the same challenge.

The dataset is therefore **index-only**: relaton-fetch's `ashrae` adapter
declares the index half (`mode :index_only`) and the records arrive from a
source that can read them. No `relaton-data-ashrae` repository exists yet,
because nothing has written a record into it.

The flavor carries the client half all the same — routing, `Pubid::Ashrae` as
its identifier, the document series a designation names, and the index reader
(`Bibliography.get` reads `PAGES_URL` and `ENDPOINT`, the same shape as every
other flavor).

## The designation

ASHRAE prints its document series in the designation: `ASHRAE Standard
62.1-2022` is a standard, `ASHRAE Guideline 36-2018` a guideline, and an
`RA<year>` suffix is the reaffirmed edition of the standard it names
(`ASHRAE Standard 62.1-2022 (RA2024)`). `Pubid::Ashrae` reads all of them:

| designation | `_type` | `ext/doctype` |
|---|---|---|
| `ASHRAE 62.1-2022` | `standard` | `standard` |
| `ASHRAE Standard 90.1-2019` | `standard` | `standard` |
| `ASHRAE Guideline 36-2018` | `guideline` | `guideline` |

`status/stage` is `reaffirmed` when the designation carries an `RA<year>`
reaffirmation, and `published` otherwise.

A designation the grammar cannot read (`ASHRAE 62.1-2022 addendum a`,
`ASHRAE 1581-RP`) is data: the record is written with its printed form and
left out of `index-v2`.

## Routing

ASHRAE owns `ASHRAE` and `ANSI/ASHRAE`. A joint `ANSI/ASHRAE/NEMA …`
designation keeps its own parse and routes to the flavor its printed lead
names. Bare `ASHRAE 62.1-2022` routes to this flavor by its prefix even where
pubid's generic router lands elsewhere: the flavor's own `Pubid::Ashrae`
parse is what reads the reference (`relaton#951`, pubid#938).

## Files

- `lib/relaton/ashrae/processor.rb` — `:relaton_ashrae`, prefix `ASHRAE`,
  dataset `ashrae-catalogue`, cache pubid `Pubid::Ashrae`.
- `lib/relaton/ashrae/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/ashrae/designation.rb` — printed designation → canonical form,
  doctype, stage.
- `spec/ashrae/` — self-contained suite; the fixtures are records the flavor's
  own model builds.
