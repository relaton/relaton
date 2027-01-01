# AAMI

`Relaton::Aami` is the AAMI (Association for the Advancement of Medical
Instrumentation) flavor. It owns the `AAMI` prefix and the Crossref prefix
`10.2345` dataset, and it is one of the five BSI-resold publishers the gem
carries as native flavors (relaton/relaton#951).

## Where the data comes from

AAMI deposits its publications with Crossref under prefix `10.2345`, typed
`book`: 358 deposits at the 2026-12-26 count. 303 of them carry a designation in
front of their own title and are this dataset's documents; the other 55 are the
guides and monographs AAMI sells beside their standards (`The HTM Succession
Planning Guide`), which carry no designation and are **skipped**, not failed.
One compendium whose own title carries a semicolon (`The Quality Management
System Compendium; QMSR Requirements …`) is not a designation at all:
`Relaton::Aami.index_exceptions` leaves its stored record out of the machine
index silently, as the BSI catalogue products.

The deposit's title prints three residual spellings the grammar reads through
normalising folds: the "(PS)" mark with a space before it (`AAMI HIT1000-3
(PS):2019`), a corrigendum before its base designation (`Corrigendum 1 to
ANSI/AAMI EQ110:2024`), and the "and" amendment chain (`ANSI/AAMI/IEC
62304:2006 and A1:2016`, relaton-data-aami#1).

The store (store.aami.org) is a Salesforce Experience Cloud application whose
`robots.txt` allows everything but whose sitemap names eighteen application
routes and no product — there is no readable catalogue behind it. The deposit is
the catalogue, and a deposit's title is the only place the designation is
stated:

```
AAMI TIR97:2019; Principles for medical device security—Postmarket risk …
ANSI/AAMI/IEC TIR80001-2-2:2012; Application of risk management …
ANSI/AAMI/UL 2800-1-3:2022; …
```

- **Producer** — relaton-fetch's `aami` adapter walks
  `api.crossref.org/prefixes/10.2345/works?filter=type:book` (one request: the
  whole corpus fits a page) and maps each deposit through
  `Relaton::Aami::Parser`.
- **Consumer** — `Bibliography.get` reads the `relaton-data-aami` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## What the record carries

- **The designation as the primary docidentifier**, verbatim as AAMI prints it,
  co-publishers and all; the ISBN a deposit is keyed by and its DOI stay beside
  it. A joint form (`ANSI/AAMI/ISO 14117:2019`, `ANSI/AAMI/UL 2800-1-3:2022`) is
  one identifier, so the co-publication is in the record's identity rather than
  in a relation to another dataset's record.
- **`ext/doctype`** from the document series the designation names:
  `technical-information-report` for a `TIR`, `consensus-report` for a `CR`,
  `standard` for everything else (an `ST` series standard, an adopted IEC or ISO
  standard, a joint ANSI/UL code).
- **Dates**: the deposit's own `published`/`issued` (the day the ISBN was
  registered, which is more precise than a year and can fall in the year before
  the designation's own) and the designation's edition year in `edition`.
- **`status/stage`**: `reaffirmed` for a designation carrying `/(R)<year>`
  (`ANSI/AAMI/ISO 27185:2012/(R)2017`), `published` otherwise.
- **The publisher** is the flavor's own record — `Association for the
  Advancement of Medical Instrumentation`, abbreviation `AAMI`, identifier `uri
  https://www.aami.org/` — with Crossref's own publisher contributor dropped so
  the publisher is stated once.
- **`type: standard`**, though the deposit types a standard as a `book` because
  AAMI sells it as one.

Two departures from `Relaton::Doi::Parser`'s reading of a `book`-typed work,
both because a standard is not a book chapter:

- **`place` is stated, not looked up.** The deposit carries no
  `publisher-location`, so the shared parser would spend a Crossref query per
  record on a lookup that can only miss. AAMI's place (`Arlington, VA`) is
  stated instead.
- **A deposit's `has-part` relations are dropped.** They name the publication's
  own chapters and front matter (`…9781570207259.ch1` is "Front matter (Title
  page, Copyright, …)"): the internal structure of one document, and resolving
  each would cost another Crossref query. Every other relation type a deposit
  may state is kept — the 358 deposits carry no other.

## The missing half: `Pubid::Aami`

The grammar is the other half of this flavor and lands separately
(relaton/relaton#951). Until it does:

- **No record can be indexed.** `Designation#pubid` answers nil (and logs the
  reason once per Ractor), so `relaton-data-aami` publishes records with an
  empty `index-v2`. The documents are stored and dated correctly — only the
  index half waits.
- **The processor declares no pubid flavor.** Declaring one would raise
  `NameError` out of `Core::Processor#prefixes`, which
  `Registry#processors_by_prefix` calls on *every* flavor — one missing grammar
  would take the whole registry's routing down. With no pubid flavor the flavor
  falls back to its `AAMI` prefix, `Db` keys its cache with the legacy string
  key, and a reference answers "not found" instead of a raise.

Both are guarded on `defined?(::Pubid::Aami)`, so the flavor needs no change
when the grammar lands: the specs that exercise the index half skip themselves
until then and light up on their own.

## Files

- `lib/relaton/aami/processor.rb` — `:relaton_aami`, prefix `AAMI`, dataset
  `aami-crossref`.
- `lib/relaton/aami/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/aami/designation.rb` — the title's leading designation → printed
  designation, series, year, stage.
- `lib/relaton/aami/parser.rb` — Crossref work → `Relaton::Aami::ItemData`.
- `spec/aami/` — self-contained suite; the fixtures are six real deposits, one
  per designation shape, and the records the parser builds from them.
