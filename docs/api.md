# API

`Relaton::Api` is the API (American Petroleum Institute) flavor. It owns the
`API` prefix and its own `api` dataset, and it is one of the five BSI-resold
publishers the gem carries as native flavors (relaton/relaton#951): BSI's
storefront resells about 1.2k API designations.

**The name.** `Relaton::Api` matches `Pubid::Api` and the dataset slug `api`, as
every other flavor matches its pubid grammar. It is not the api.relaton.org
client — that is `Relaton::ApiClient` (and `Db::ApiResolver`, the tier that
consults it) — and there is no autoload or constant clash between them.

## No readable source yet

The flavour ships the client half (routing, the identifier, the document
series, the index reader) and **no producer**, because API publishes no
catalogue a crawler can read. The evidence, gathered 2026-12-26:

| probe | answer |
|---|---|
| `https://ecommerce-prod-apim.azure-api.net/catalog/standards/0606` | `401 Access denied due to missing subscription key` — the store's product data is an Azure APIM endpoint behind a subscription key the public site's React bundle carries (`Ocp-Apim-Subscription-Key`), not an open one |
| `https://www.apiwebstore.org/standards/0606` | a React application that renders no product data server-side — the title is `Webstore \| Standards` and the fields arrive by XHR |
| `https://www.apiwebstore.org/-/media/project/api/webstore/sitemap/sitemap.xml` | 405 URLs: 261 `/standards/<code>`, 34 `/datasheets/<code>?edition=N`, 100 `/statisticsreports/` — **numbered by a store code** (`0606`), not by a public designation, so a crawl reads no designation, title or date from it |
| Crossref, API as a member | no API member or prefix found; API deposits no DOIs |
| BSI reseller (relaton-data-bsi `data/`) | ~1.2k unindexed foreign-policy API rows — a second-hand source, see below |

This is the same wall the other four hit and the reason they are Crossref
sources: SAE (`10.4271`), ASTM (`10.1520`) and AAMI (`10.2345`) deposit DOIs;
ASME publishes its products API. API does none of the three.

## What the flavour carries

- **Routing**: `API …` parses as `Pubid::Api` and routes by its exact parse; a
  bare `API 5L` is a typeless standard the grammar reads. `Processor` is
  `:relaton_api`, prefix `API`, dataset `api-catalogue`.
- **`Designation`**: the document series, read off the parsed identifier's own
  type key (`_type` is the key the index row carries):

  | `Pubid::Api` type | `ext/doctype` |
  |---|---|
  | `recommended-practice` | `recommended-practice` |
  | `technical-report` | `technical-report` |
  | `publication` | `report` |
  | `bulletin` | `bulletin` |
  | specification, standard, typeless-standard, continuous-operations-standard, mpms | `standard` |

  `API SPEC 5L` → `standard`, `API STD 650` → `standard`, `API RP 14C` →
  `recommended-practice`, `API TR 1142` → `technical-report`. A designation the
  grammar cannot read yet (`API Publ 4704`, `API MPMS 14.1`) keeps its printed
  form as data.
- **`Bibliography`**: the index reader every index-based flavor has — the
  `relaton-data-api` Pages index (`PAGES_URL`) and the document from `ENDPOINT`
  (raw GitHub). `processors_by_prefix` and `Db` route and key through it.

### Two gaps a producer will close

- **A year argument selects nothing.** An API designation prints no edition
  year (`API STD 650` is every edition), so the index row carries none and
  folding a year into the query narrows it to no row. The record stays
  reachable undated.
- **`code of practice` and `chapter` have no designation-level marker.** The
  grammar's API types do not name either, so a record that is one would get
  that doctype from its source, not from its printed designation.

## Where records may come from

1. **The BSI reseller rows** (`relaton-data-bsi/data`, ~1.2k unindexed API
   rows, issue relaton-data-bsi#4) — a proposal to seed `relaton-data-api` from
   them with BSI provenance is in flight (relaton/relaton#951); not implemented.
2. **A future API endpoint** that answers a designation and a title — the
   store's APIM key or an allowlisted API would open it.

## Files

- `lib/relaton/api/processor.rb` — `:relaton_api`, prefix `API`, dataset
  `api-catalogue`, cache pubid `Pubid::Api`.
- `lib/relaton/api/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/api/designation.rb` — the printed designation → parsed pubid,
  document series, doctype.
- `spec/api/` — self-contained suite; the fixtures are four records built with
  the flavour's own model and the index rows a producer writes for them.
