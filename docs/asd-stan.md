# ASD-STAN

`Relaton::AsdStan` is the ASD-STAN flavor — the standardization body of the
Aerospace, Security and Defence Industries Association of Europe (ASD). It owns
the `ASD-STAN` prefix and the tokens its programmes print without it (`S1000D`,
`SX000i`, `ASD-STE100`, `SM-0001`), which `Pubid::AsdStan.prefixes` states. It
is one of the five BSI-resold publishers the gem carries as native flavors
(relaton/relaton#951).

## Where the data comes from

ASD-STAN publishes its catalogue as five **listing pages** on
`www.asd-europe.org/standards-specifications/`, one per programme, with no API,
no sitemap of its own and no Crossref source:

| page | documents |
|---|---|
| `safety-quality/safety-management-system-sms-standard/` | `SM-0001` Issue B, Issue C, and the `SM-0001.01` supplement |
| `integrated-product-support/s-series-of-ips-specifications/` | the S-Series: `S1000D`, `S2000M`, `S3000L`, `S4000P`, `S5000F`, `S6000T`, `SX000i` |
| `integrated-product-support/ips-specification-software-evaluation-checklists/` | the three `ASD S Series Checklist …` documents |
| `simplified-technical-english/` | `ASD-STE100` |
| `integrated-product-support/performance-based-contracts-pbc/` | two CSSTOG guidance documents, which state no designation |

Fourteen documents at the 2026-12-27 count. Each page's shape is its own:

- the **SMS** page states each document as a heading carrying the designation,
  the issue and an eight-digit date — `SMS Standard SM 0001 Issue C 20251118` —
  linked to the document's PDF on `umbraco.asd-europe.org`;
- the **S-Series** page links each specification's own `s-series.org` site by
  its URL slug (`/s1000d/` is `S1000D`), and that site states the
  specification's title as a sentence about it (`S1000D is an international
  specification …`);
- the **checklists** page carries one heading per checklist, linked to its PDF;
- the **STE** page names `ASD-STE100` and states no issue; the download is a
  Google Form, not a file link;
- the **PBC** page's two documents are CSSTOG guidance with no designation, so
  there is no identifier to key a record on: the crawl skips them, as AAMI's
  skips the guides and monographs with no designation.

- **Producer** — relaton-fetch's `asd_stan` adapter walks the four document
  listing pages (and the S-Series sites for their titles) at one request a
  second and maps each entry through `Relaton::AsdStan::Parser`. The
  designation is the primary docidentifier (type `ASD-STAN`), in the canonical
  form the grammar renders, and `ext` gets the programme as doctype and flavor
  `asd_stan`.
- **Consumer** — `Bibliography.get` reads the `relaton-data-asd-stan` Pages
  index (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## The designation

ASD-STAN prints its designations in three shapes, all read by
`Pubid::AsdStan`:

| printed | canonical | `_type` | `ext/doctype` |
|---|---|---|---|
| `S1000D`, `SX000i` | as printed | `ips-specification` | `ips-specification` |
| `ASD-STE100 Issue 9` | as printed | `simplified-technical-english` | `simplified-technical-english` |
| `SM 0001 Issue C` | `SM-0001 Issue C` | `safety-management-standard` | `safety-management-standard` |
| `ASD-STAN EN 9100:2018` | as printed | `european-standard` | `european-standard` |
| `ASD-STAN prEN 9100:2018` | as printed | `proposed-european-standard` | `european-standard` |
| `ASD-STAN TR 100` | as printed | `technical-report` | `technical-report` |

The Safety Management System standard prints its token with a **space** (`SM
0001`); `Designation.for` joins it to the hyphenated spelling the grammar
reads. The issue a designation carries (`Issue C`, `Issue 9`) is the
document's edition.

A designation the grammar cannot read — the three `ASD S Series Checklist …`
documents, which have no grammar rule — is data: the record is written with
the page's printed form and left out of `index-v2`.

## Doctype, dates, stage

The doctype is read off the parsed identifier's own type key: the programme a
document belongs to is what ASD-STAN's designations state (table above).

A `proposed-european-standard` (`prEN …`) is a `draft`; everything else is
`published` — the listing pages carry no withdrawn or superseded marker.

`date` is the date the SMS page's heading states (`20251118` → 2025-11-18).
The S-Series specifications and STE state no publication date on their sites,
so their records carry no date rather than an invented one.

The publisher is the flavor's own record — `ASD-STAN`, abbreviation
`ASD-STAN`, identifier `uri https://www.asd-europe.org/standards-specifications/`.
No abstract is copied. `source` holds the document's own file or page (`src`)
and, where the entry was read off a listing page, that page (`citation`).

## Files

- `lib/relaton/asd_stan/processor.rb` — `:relaton_asd_stan`, prefix
  `ASD-STAN`, dataset `asd-stan-catalogue`, cache pubid `Pubid::AsdStan`.
- `lib/relaton/asd_stan/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/asd_stan/designation.rb` — printed designation → canonical
  form, doctype, stage.
- `lib/relaton/asd_stan/parser.rb` — listing entry → `Relaton::AsdStan::ItemData`.
- `spec/asd_stan/` — self-contained suite; the fixtures are real listing
  entries and the records the parser builds from them.
