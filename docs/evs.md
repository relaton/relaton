# evs — architecture notes

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

relaton-evs retrieves Estonian standardisation (EVS, Eesti Standardimis- ja
Akrediteerimiskeskus) bibliographic data using the Relaton model. Like CEN/BSI,
it publishes **no index and has no data repo**: the flavor **scrapes** the EVS
e-shop (`www.evs.ee`) with the shared HTTP agent. Reference handling is entirely
`Pubid::Evs` (the `:evs` flavor, registered in pubid's registry). EVS records
are dominated by **adoptions**: `EVS-EN …` adopts a European document,
`EVS-EN ISO …` a European adoption of an international one, `EVS-ISO …` /
`EVS-IEC …` adopt international documents directly. The adoption is expressed
with `adoptedFrom` relations parsed from the page's "Base Documents" group.

## Development

```bash
bundle exec rake spec:evs                       # the EVS suite
cd spec/evs && bundle exec rspec -I . relaton/evs/docidentifier_spec.rb
```

(No gem-local rubocop config; the monorepo root config applies.)

## Architecture

Namespace: `Relaton::Evs`. This is the **BSI/CEN shape**: parse the query with
pubid, select the hit with pubid, back the `Docidentifier` with pubid. No
`INDEXFILE`, no `pubid_class:`, no data repo. **Don't add an index** (unless a
`relaton-data-evs` repo appears — relaton#164 tracks that possibility).

Retrieval flow:

1. **Bibliography** (`lib/relaton/evs/bibliography.rb`) — `get(code, year,
   opts)` / `search` / `parse`. `parse` wraps `Pubid::Evs.parse` and **raises**
   on an unrecognized query (root CLAUDE.md law); only the data side rescues,
   in `Hit#pubid`. `get` keeps an early `nil` for an **empty** reference and
   accepts the flavor's own pubid without mutating it (`Relaton::Db` hands it
   the parse it routed). Transport errors are rescued **by name**
   (`Net::ReadTimeout`, `Net::OpenTimeout` → `Relaton::RequestError`, which
   `Db#net_retry` retries).
2. **HitCollection** (`hit_collection.rb`) — the search is a **direct slug
   probe**, not a form submit: the catalogue URL is the printed reference
   slugified (`EVS-EN 18216:2026` → `/en/evs-en-18216-2026`), so the product
   page exists iff the reference denotes a published document. A miss
   **redirects** to `/page-not-found` (HTTP 302, followed by the HTTP agent) — that
   redirect target is the "no hit" signal; a hard 4xx/5xx raises
   `Relaton::Core::HttpError` and is a miss (`hits` rescues to `[]`).
   The `et`/`et-en` language codes probe the `/et/` locale, which serves the
   Estonian-language product.
   - **The hit's `code` keeps the language code** (only the slug derivation
     strips it): the filter `query === hit.pubid` needs the language ON the
     hit for a language-carrying query to match its own record.
   - A reference **without a year** probes `…-<number>` and misses — the
     catalogue URL always carries the year. "Not found." is honest there; do
     not add a search-endpoint fallback without evidence the shop renders one
     server-side (its search is client-rendered).
   - Slug shapes verified against the live catalogue: plain `EVS 945:2023`,
     `EVS-EN 16798-1:2019`, `EVS-EN ISO 14001:2026`, the ETSI face
     `EVS-EN 301 406-1 V3.2.1:2026`, `EVS-EN IEC 61000-4-30:2026`.
   - **The consolidated document has its own page, suffixed
     `-consolidated`** (`#consolidated?`). "Main + amendment"
     (`EVS-ISO 28000:2022+A1:2024`) and the amendment alone
     (`EVS-ISO 28000:2022/A1:2024`) slugify to the same characters, so without
     the suffix a consolidated citation lands on the **amendment's** page and
     answers with the amendment's designation — a silent wrong-document hit.
     "Consolidated" is read from the identifier, never from the string: the
     `+` supplement separator on the EVS identifier itself (a direct
     international adoption carries its own supplements), or a `consolidates`
     edge on the adopted European document (pubid#806 — an EN adoption of a
     consolidated bundle keeps the supplement behind its `base` chain).
3. **Hit** (`hit.rb`) — `item` lazy-loads the detail page via the scraper;
   `pubid` memoizes the hit code parsed with pubid and is **nil** when the
   grammar cannot read it.
4. **Scraper** (`scraper.rb`) — Moxml/XPath over the product page:
   `h1` → docidentifier, `h2.product-title` → title (`Bib::Title.from_string`
   splits " - " into intro/main — it returns an Array, don't re-wrap), the
   "Valid from dd.mm.yyyy" badge → `published` date, "Base Documents" →
   `adoptedFrom` relations (a double adoption lists both bases in ONE text
   node, `ISO 14001:2026; EN ISO 14001:2026` — split on the semicolon), the
   scope tab (`div#tab-1`) → abstract, ICS group links → `Ext.ics` via
   `Isoics`. Contributor/copyright: the EVS organization (publisher); place
   Tallinn.
   - **Two of those labels are translated on the Estonian page** the `et` /
     `et-en` queries probe: the date badge reads "Kehtiv alates" and the base
     documents group "Alusdokumendid". Both spellings are matched
     (`VALID_FROM_LABELS`, `BASE_DOCUMENTS_LABELS`); matching the English
     label alone silently dropped the date and every `adoptedFrom` relation
     from an Estonian-language record. The ICS heading
     ("Tegevusala (ICS grupid)") still carries the `ICS` token the XPath
     matches, and every other selector is structural.
   - **An amendment record does not link to the base EVS edition**, and that
     is the catalogue's shape, not a scraper miss: the amendment page's Base
     Documents group names the EN/ISO *amendment* documents
     (`ISO 9001:2015/Amd 1:2024; EN ISO 9001:2015/A1:2024` for
     `EVS-EN ISO 9001:2015/A1:2024`), and its "Standard history" `Main` row is
     unreliable (that page names the draft, `prEN ISO 9001`). The consolidated
     page does list both members, so a `+A1` record carries its base edition
     and its amendment. Synthesizing the missing edge from the reference would
     need a pubid `#base_document` for EVS: the supplement sits either on the
     EVS identifier itself or behind the CEN `base` chain, so
     `exclude(:supplement)` does not reduce either form (relaton#655).
5. **ItemData / models** (`item_data.rb`, `model/`) — `Relaton::Evs::ItemData`
   extends `Relaton::Bib::ItemData`; `Ext` adds a `StructuredIdentifier`
   (docnumber/partnumber from the pubid **root**, agency "EVS"). There is no
   `relaton-model-evs` gem, so `Ext` does not override `get_schema_version`
   (inherits the nil default, like the other ten model-less flavors). The
   **shared ext grammar requires a `doctype`** — `fetch_doctype` always emits
   one (`standard`; `technical-specification`/`technical-report` for the
   `EVS-TS`/`EVS-TR` faces), or the validation against `biblio-compile.rng` fails.

### `#root` is the accessor that answers for every form

A `NationalAdoption` (`EVS-EN ISO 9001:2015/A1:2024`) holds the origin
standard's number and year behind its `base` chain (base = the CEN/CENELEC
document; `AdoptedEuropeanNorm#adopted` = the ISO document; `#root` recurses),
so the year, number and part are read from `#root`. An `InternationalAdoption`
(`EVS-ISO 9001:2015`) or `EstonianStandard` (`EVS 945:2023`) is its own root.

### `Docidentifier` — the year rule

`Relaton::Evs::Docidentifier` (`model/docidentifier.rb`, `< Bib::Docidentifier`)
parses its `content` into `@pubid` (DATA side: lazy `require "pubid"`, rescues
`LoadError`/`StandardError`; a foreign value stays verbatim with `@pubid` nil).
`Pubid#exclude` returns a **copy**, so each mutator replaces `@pubid` and
re-renders through the aliased `store_content`. **`remove_date!` drops the
LAST year**: on a supplement (`EVS-EN ISO 9001:2015/A1:2024`) the supplement's
year goes first (`exclude(:supplement_year)` → `…/A1`), the base year only
when there is none. `to_all_parts!` wraps in pubid's `AllParts` — `content`
stays the part-and-date-stripped string on purpose; `#pubid` renders the
"(all parts)" marker.

### Printed separator is identity

`EVS EN 18216:2026` (space) and `EVS-EN 18216:2026` (hyphen) parse to the same
class and root, but each renders back **as written** — pubid preserves the
input's separator. Never compare EVS identifiers by `to_s`; compare by parse
(`===`, `root.number`).

### Designation coverage, and the gaps that are not this flavor's

Measured against the shop's own sitemap (2026-12-05, EN locale). Every family
the grammar reads resolves, or answers `nil` because the shop lists no such
product:

| family | products | state |
| --- | --- | --- |
| `EVS-EN …` | 16,285 | resolves |
| `EVS-EN ISO …` | 4,037 | resolves |
| `EVS-EN IEC …` | 1,290 | resolves |
| `EVS-ISO …` | 246 | resolves |
| `EVS-HD …` | 192 | 64 resolve; the series face does not parse (below) |
| `EVS-EN ISO/IEC …` / `EVS-ISO/IEC …` | 63 / 54 | resolves |
| `EVS-IEC …` | 35 | resolves |
| `EVS-TS …` | 3 | resolves; the shop prints `EVS/TS` (below) |
| `EVS-CEN …`, `EVS-CLC …`, `EVS-CEN/CLC …`, `EVS-TR …` | 0 | catalogue gap: `nil`, not a parse failure |

730 single-amendment `-consolidated` pages are reachable through the suffix
rule above. **Three printed forms still raise `Pubid::Errors::ParseError`** —
pubid grammar gaps (pubid#822 follow-up), not processor defects, so they are
reported rather than worked around here:

- the shop prints the TS face with a slash — `EVS/TS 1:2025` (3 products) —
  while the grammar reads `EVS-TS`;
- the HD series designation — `EVS-HD 120 S1:2003` (128 of the 192 HD
  products) — has no CEN series component to parse into;
- a chain of amendments behind one year — `EVS-IEC 60050-131:2013+A1+A2+A3:2021`
  (67 consolidated products).

### Registration

`Processor` (`processor.rb`) sets `@short = :relaton_evs`, `@prefix = "EVS"`,
`@pubid_flavor = :Evs` (prefixes sourced from `Pubid::Evs.prefixes`) and
`@defaultprefix = %r{^EVS[\s-]}`. It lazy-`require_relative`s `../evs` inside
each method, like every other flavor (`spec/relaton/lazy_loading_spec.rb`
guards that). `lib/relaton.rb` lists `:Evs` in `FLAVOR_PATHS`; `Db::Registry::SUPPORTED_GEMS`
lists `relaton/evs`; EVS has no grammar of its own and validates against `grammar/biblio-compile.rng`
(the shared `biblio-standoc` ext already models doctype/flavor/ics/
structuredidentifier, and its `DocRelationType` carries `adoptedFrom`).
