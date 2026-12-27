# AIA

`Relaton::Aia` is the AIA (Aerospace Industries Association of America) flavor,
the publisher of the National Aerospace Standards. It owns the `AIA` prefix and
the tokens its standards print without it — `NAS`, `NASM`, `NAM`, `NA`, `MS`,
`SGC` — which `Pubid::Aia.prefixes` states. It is one of the five BSI-resold
publishers the gem carries as native flavors (relaton/relaton#951).

## Where the data comes from

AIA publishes its catalogue as **NAS/NASM mailings**: one PDF memorandum a
month at `https://www.aia-aerospace.org/standards/`, addressed to the National
Aerospace Standards Committee. Fourteen public mailings at the 2026-12-27 count
(the `25-10` … `26-10` series), holding 198 standards between them.

A mailing is a fixed-column table, one row per standard:

```
 NAS No.            Date          Rev    Status   Project/Custodian   3D   Title
 NAS1032       October 31, 2026     8       **      P755AIA-20207       Y    NUT, SELF-LOCKING, PLATE, …
 NAS9927       October 31, 2026     1       X       CARS1005            N    SAFETY MANAGEMENT SYSTEM …
```

and it closes with the legend its `Status` column is keyed by:

```
 **  New Revision        *  Inactive for New Design
 +   New Standard        X  Cancelled
 R   Reaffirmed          RA Reactivated
 S   Stabilized          A  Amendment
```

There is no catalogue search, no JSON endpoint and no Crossref source: AIA
deposits no DOIs, and the standards are not on any per-document page. **The
mailings are the dataset** — one row per record, and a row's designation range
(`NAS1121-NAS1128`) is one record naming the range, as the mailing lists it.

- **Producer** — relaton-fetch's `aia` adapter reads each mailing PDF
  (`pdftotext -layout`, the tool the Adobe adapter reads its tech-note covers
  with) and maps each row through `Relaton::Aia::Parser`. The designation is
  the primary docidentifier (type `AIA`), the project/custodian stays beside it
  as `AIA-PROJECT`, and `ext` gets the series as doctype and flavor `aia`.
- **Consumer** — `Bibliography.get` reads the `relaton-data-aia` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## The designation

A row's designation is its designation column joined to its revision column:
`NAS1032` + `8` is `NAS1032 Rev 8`, which `Pubid::Aia` reads whole and renders
as it reads it, so a row's own spelling **is** the canonical form. The series a
designation names is the doctype:

| `_type` | printed | `ext/doctype` |
|---|---|---|
| `part-standard` | `NAS1032 Rev 8`, `NASM45938/3` | `standard` |
| `military-standard` | `MS24665` | `military-standard` |
| `report` | `AIA R-017` | `report` |

A designation the grammar cannot read is data: the record is written with the
mailing's printed form and left out of `index-v2`.

## Stage, dates, language

`status/stage` is the row's status code read through the memorandum's own
legend: `X` (cancelled) is `cancelled`, `R` (reaffirmed) `reaffirmed`, `S`
(stabilized) `stabilized`, `*` (inactive for new design)
`inactive-for-new-design`; a code the legend names no other stage for — a new
revision or a new standard, which is what most of a mailing carries — is
`published`.

`date` is the date the mailing was **circulated**: the memorandum's own date,
which is the only date a mailing states. It is a circulation to the committee
and not a publication date, so it is typed `circulated` rather than
`published`.

The publisher is the flavor's own record — `Aerospace Industries Association of
America, Inc.`, abbreviation `AIA`, identifier `uri
https://www.aia-aerospace.org/`. The document's `source` is the mailing that
announces it, since AIA publishes no per-standard page. Titles are the
mailing's own, upper case as printed. No abstract is copied: a mailing carries
none.

## Files

- `lib/relaton/aia/processor.rb` — `:relaton_aia`, prefix `AIA`, dataset
  `aia-nas-mailing`, cache pubid `Pubid::Aia`.
- `lib/relaton/aia/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/aia/designation.rb` — designation + revision → printed
  designation, canonical form, doctype.
- `lib/relaton/aia/parser.rb` — mailing row → `Relaton::Aia::ItemData`.
- `spec/aia/` — self-contained suite; the fixtures are real mailing rows and
  the records the parser builds from them.
