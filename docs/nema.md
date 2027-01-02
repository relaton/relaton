# NEMA

`Relaton::Nema` is the National Electrical Manufacturers Association flavor.
It owns the `NEMA` prefix and the `ANSI NEMA` / `ANSI/NEMA` forms the NEMA
Standards Store prints, and its dataset is the store's commerce API
(`nema-store`, crawled into `relaton-data-nema`).

## Where the data comes from

NEMA publishes and sells its standards through the NEMA Standards Store
(`https://www.makeitelectric.store/us`); the storefront reads its catalogue
from `https://commerce.makeitelectric.store/store/products` with the
storefront's publishable API key. The store lists ~927 products: the NEMA
series (`NEMA MG 10070-2026`, `NEMA ICS 2-2002, Part 9 (R2007, R2013)`, ...),
the store's space form `ANSI NEMA MW 01000-2025`, joint `ANSI/NEMA …`
designations and the co-published `ANSI/ASHRAE/NEMA Standard 201-2016
(RA2020)`.

The flavor is index-based, following the SAE/NISO pattern:

- **Producer** — `Relaton::Fetch::Fetchers::Nema` in `relaton-fetch` (`relaton-fetch nema`) walks
  `/store/products?limit=100&offset=N&fields=…` (one request a second
  through `Core::Pacer`; 429/5xx and transport errors retried with back-off,
  five attempts, then `RequestError`, because a partial crawl would publish
  a partial index). Each product's designation is its `subtitle`, read by
  `Designation` with `Pubid::Nema::Identifier.parse`; the record's primary
  docidentifier is the designation exactly as the store prints it (type
  `NEMA`), the title is the product title, the publication date and status
  come from `standards_product`, the PDF variant's page count, file size and
  format go in `size`, and the store product URL and product id are sources.
  `ext` gets doctype `standard`, flavor `nema`. Only factual bibliographic
  metadata is copied: no abstract, and `fetched` is cleared (a data file
  carries no fetch date, or every daily crawl would rewrite every file);
  `Bibliography#fetch_doc` sets it when it reads a document. A designation
  `Pubid::Nema` cannot read is written to `data/` but left out of the index
  and recorded in the crawl's errors — the document is unindexed, never
  lost.
- **Consumer** — `Bibliography.get` reads the `relaton-data-nema` Pages
  index (`PAGES_URL`) and the document from `ENDPOINT` (raw GitHub).

## Routing and lookups

- `NEMA …` and the store's space form `ANSI NEMA …` route to this flavor:
  an exact `Pubid::Nema` parse, or the flavor's default prefix regex for
  the space form (which `Pubid::Nema` renders with a slash, so the parse is
  not exact).
- `ANSI/NEMA …` parses as `Pubid::Nema` and is routed to ANSI as its printed
  lead; ANSI's co-publisher fall-through asks NEMA (its parse names NEMA as
  co-publisher).
- `ANSI/ASHRAE/NEMA …` is claimed by NEMA's default prefix regex (the
  grammar's own parse of the co-published form).
- `ANSI C78…`, and other ANSI-led designations that do not name NEMA, stay
  ANSI/IEEE: NEMA claims no bare `ANSI …` reference.

## Files

- `lib/relaton/nema/processor.rb` — `:relaton_nema`, prefix `NEMA`,
  dataset `nema-store`, cache pubid `Pubid::Nema`.
- `lib/relaton/nema/bibliography.rb` — index lookup and document fetch.
- NEMA Standards Store producer: `relaton-fetch` `lib/relaton-fetch/fetchers/nema.rb`.
- `lib/relaton/nema/designation.rb` — store subtitle → designation and
  pubid.
- `spec/nema/` — self-contained suite; fixtures are store pages and the
  DataFetcher's output over them.
