# CSA

`Relaton::Csa` is the CSA Group (Canadian Standards Association) flavor. It
owns the `CSA` prefix and the `CAN/CSA` form its Canadian-adopted standards
print with, which `Pubid::Csa.prefixes` states. It is one of the five
BSI-resold publishers the gem carries as native flavors (relaton/relaton#951).

## Where the data comes from — none a crawler can read

**CSA Group publishes no catalogue a crawler can read** (probed 2026-12-27):

* `www.csagroup.org` redirects to `store.csastandards.org`, and the store
  answers every request — the root, the store search, a document page — with
  `403` and a Cloudflare JS bot challenge. The challenge was not bypassed.
* CSA Group has no Crossref member prefix carrying standards, so there is no
  Crossref fallback either.

The dataset is therefore **index-only**: relaton-fetch's `csa` adapter declares
the index half (`mode :index_only`) and the records arrive from a source that
can read them. No `relaton-data-csa` repository exists yet, because nothing has
written a record into it.

The flavor carries the client half all the same — routing, `Pubid::Csa` as its
identifier, the document class a designation names, and the index reader
(`Bibliography.get` reads `PAGES_URL` and `ENDPOINT`, the same shape as every
other flavor).

## The designation

CSA prints its standard numbers with a letter prefix and a year, with either
separator (`CSA A123.1:19`, `CSA Z662-23`, `CSA C22.1-21`), and marks an
adopted or amended document in the designation itself (`CAN/CSA-Z662`,
`CSA Z243.1-09 (R2019)`). `Pubid::Csa` reads them:

| designation | `_type` | `ext/doctype` |
|---|---|---|
| `CSA A123.1:19` | `standard` | `standard` |
| `CSA C22.1-21` | `standard` | `standard` |
| `CAN/CSA-Z662` | `canadian-adopted` | `canadian-adopted` |
| `CSA Z243.1-09 (R2019)` | `standard` | `standard` |

`status/stage` is `reaffirmed` when the designation carries a `(R<year>)`
reaffirmation, and `published` otherwise.

A designation the grammar cannot read (`CSA SPE-100`) is data: the record is
written with its printed form and left out of `index-v2`.

## Routing

CSA owns `CSA` and `CAN/CSA`. A joint `ASME A112.19.1/CSA B45.2` designation
is `Pubid::Asme`'s and routes to ASME by its printed lead, whose co-publisher
fall-through asks this flavor; a bare `CSA B45.2` routes here.

## Files

- `lib/relaton/csa/processor.rb` — `:relaton_csa`, prefix `CSA`, dataset
  `csa-catalogue`, cache pubid `Pubid::Csa`.
- `lib/relaton/csa/bibliography.rb` — index lookup and document fetch.
- `lib/relaton/csa/designation.rb` — printed designation → canonical form,
  doctype, stage.
- `spec/csa/` — self-contained suite; the fixtures are records the flavor's
  own model builds.
