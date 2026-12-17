# ANSI

`Relaton::Ansi` owns the `ANSI` prefix; it holds no index and no data repo.
ANSI publishes no machine-readable catalogue — `webstore.ansi.org` answers a
script with a Cloudflare challenge (403), and the owner's request to ANSI for
collection access is pending (relaton#45). A small curated set of records
lives in `data/ansi/`: `ANSI X9.62-2005` is served from the official ANSI
Webstore record archived by the Internet Archive.

## Routing

Every `ANSI …` reference parses as a `Pubid::Ansi::Identifier`, so it routes
to this flavor by its parse (`Registry#route`), not to IEEE by a prefix
regex as before the flavor existed. A fetch then falls through
(`Db#copublisher_fetch`) to the co-publishers' flavors, each with its own
parse, key and cache:

- `ANSI/IEEE 528` → IEEE, which holds the ANSI/IEEE designations
  (`publisher: ANSI/IEEE` rows in `relaton-data-ieee`).
- `ANSI C63.4` and every other bare designation names no co-publisher, and
  `Processor#copublishers` names IEEE for it: the series IEEE administers
  for ANSI (C37, C42, C63, N135, …) are IEEE rows. This keeps every answer
  the IEEE lead gave before the flavor.
- `ANSI/NISO Z39.88-2004` → NISO, whose flavor holds the joint designations
  from NISO's Crossref deposits (`10.3789`) and reads the ANSI-led form
  through `Relaton::Niso::Processor#cache_pubid`.
- `ANSI/UL 94-2023`, `ANSI/ASHRAE 90.1-2019` name co-publishers whose
  flavors do not exist yet: skipped, not found. When a developer's data
  lands, its flavor answers through the same fall-through with no
  re-plumbing.
- `ANSI/ISO 9899:1990` → ISO, whose grammar cannot read an ANSI-led form:
  skipped with a log line, until ISO's data carries them.

A reference no grammar parses keeps today's path: IEEE's `defaultprefix`
claims `ANSI <text>` and answers through its substring scan
(`IEEE::Bibliography.parse_pubid` falls back to the raw String), so the
ANSI processor is registered **after** IEEE in
`Relaton::Db::Registry::SUPPORTED_GEMS`.

## Records

An ANSI record is a plain `Relaton::Bib::ItemData` (as EU's are): the
`Processor#from_xml`/`#from_yaml` read `Relaton::Bib::Item`. The
`grammar_hash` stamps `Relaton::VERSION`; ANSI writes only cache rows of its
own misses today, and they expire with the gem version like every flavor's.

`Bibliography.get` loads the YAML records in `data/ansi/` and returns the one
whose `Pubid::Ansi` identifier matches the query (subset match; an explicit
year must equal the record's year). A query whose designation has no record
still answers nil and falls through to the co-publishers. The record for
`ANSI X9.62-2005` (`data/ansi/ansix9622005.yaml`) names the publisher as the
Accredited Standards Committee X9, Inc. and carries the source URL of the
official ANSI Webstore page captured at
<https://web.archive.org/web/20190208000221/https://webstore.ansi.org/Standards/ASCX9/ANSIX9622005>;
it copies only the factual bibliographic fields, not the page's abstract.

## Data sources (relaton#45 plan)

Per the plan the owner agreed to: build the data per accredited developer
instead of from the webstore — NISO through Crossref, X9, and so on — once
each source is settled. ANSI's own collection access (API or allowlist)
would re-point the flavor at the webstore. A curated record is the fallback
for a document whose only public record is an archived official page; bulk
X9 and NISO data wait for a machine-readable source and the `relaton-data-ansi`
dataset.
