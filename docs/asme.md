# ASME

`Relaton::Asme` is the ASME (American Society of Mechanical Engineers) flavor.
It owns the `ASME` prefix and its own catalogue dataset, and it is one of the
five BSI-resold publishers the gem carries as native flavors
(relaton/relaton#951): BSI's storefront resells about 1.5k ASME designations,
and those rows belong to this flavor rather than to a BSI one.

## Where the data comes from

ASME publishes its catalogue as a **public JSON API**:
`https://www.asme.org/api/products?productLine=Books&page=N` — 1,286 products
in 52 pages of 25 at the 2026-12-26 count, of which **678 are codes and
standards** (`ProductLine: "Codes-Standards"`; the other 608 are ASME Press
books, which a record filter drops). No credential, no CAPTCHA, and
`robots.txt` allows the path.

The Crossref route is not available here, which is what makes this flavor the
exception among the five: ASME's Crossref prefix `10.1115` holds 274k works of
which **17** are of type `standard` — the rest are journal and conference
papers. The catalogue is the dataset.

A product carries every edition it still sells grouped on one record:

```json
{ "ParentProductCode": "B73.1",
  "ProductCode": "J0192T",
  "ProductURL": "/codes-standards/find-codes-standards/b73-1-…?productKey=J0192T",
  "Title": "B73.1 - Specification for Horizontal End Suction Centrifugal Pumps …",
  "WebsiteProductGrouping": {
    "FullDesignator": ["B73.1"], "Editions": ["2026", "2020"],
    "Languages": ["EN"], "Formats": ["PDF"],
    "DocumentPageTitle": "Specification for Horizontal End Suction Centrifugal …" } }
```

**Every edition is its own document** — 678 products expand to 1,162 records —
and each names its neighbours: the 2020 edition of `B73.1` carries
`hasSuccessor` → `ASME B73.1-2026`, and the newest carries `successorOf` → the
one before it.

- **Producer** — relaton-fetch's `asme` adapter walks the 52 pages at one
  request a second and maps each product × edition through
  `Relaton::Asme::Parser`. The designation is the **primary** docidentifier
  (type `ASME`), the product SKU stays beside it as `ASME-PRODUCT`, and `ext`
  gets the designator family as doctype and flavor `asme`.
- **Consumer** — `Bibliography.get` reads the `relaton-data-asme` Pages index
  (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## The designation

`FullDesignator` is a **list**, because one product may sell under two faces —
`A17.1` and the joint `A17.1/CSA B44` — so the entry that carries the most
identity is the primary one (the longest wins, deterministically) and a joint
code is read whole by `Pubid::Asme`: no co-publisher fall-through is needed.

`Designation.for(designator, year)` prints the publisher token and the edition
year (`ASME B73.1-2026`) and never repeats a year the designator already ends
with. Where the grammar reads the designation, the record's docidentifier is
the **canonical render** — the form a `Db` cache key parses back to — which
differs from the catalogue's print for the bilingual editions the catalogue
names `Y14.5 (SPANISH)` and pubid renders `ASME Y14.5-2009 (SPANISH)`.

A designation the grammar cannot read (`ASME STP-NU-098-2020`, the STP series;
67 of the 678 at the 2026-12-26 count) is data: the record is written with the
catalogue's printed form and left out of `index-v2`.

## Doctype, dates, language

| designator family | `ext/doctype` |
|---|---|
| `BPVC.CC.*`, `BPVC-CC-*` | `code-case` |
| `BPVC.*` | `boiler-and-pressure-vessel-code` |
| `Y14.5`, `Y14.5.1`, … | `y14.5-series` |
| everything else | `standard` |

ASME states an edition as its year and no day, so `date` is `published
<year>` and `edition` is the same year. `status/stage` is `published` — the
catalogue carries no withdrawn or superseded marker. The publisher is the
flavor's own record — `American Society of Mechanical Engineers`, abbreviation
`ASME`, identifier `uri https://www.asme.org/`. The catalogue's language codes
map onto the model's (`EN`/`EN-US` → `en`, `ES` → `es`, `PO-BR` → `pt-BR`), and
a product stating none defaults to English. No abstract is copied: the
catalogue's only free text is a lower-cased search blob with the punctuation
stripped, which is not a document abstract.

## Files

- `lib/relaton/asme/processor.rb` — `:relaton_asme`, prefix `ASME`, dataset
  `asme-catalogue`, cache pubid `Pubid::Asme`.
- `lib/relaton/asme/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/asme/designation.rb` — catalogue designator + edition → printed
  designation, canonical form, doctype.
- `lib/relaton/asme/parser.rb` — catalogue product + edition →
  `Relaton::Asme::ItemData`.
- `spec/asme/` — self-contained suite; the fixtures are five real catalogue
  products and the nine edition records the parser builds from them.
