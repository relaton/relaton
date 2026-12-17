# ANSI

`Relaton::Ansi` is a **routing-only** flavor: it owns the `ANSI` prefix but
holds no catalogue, no index and no data repo. ANSI publishes no
machine-readable catalogue — `webstore.ansi.org` answers a script with a
Cloudflare challenge (403), and the owner's request to ANSI for collection
access is pending (relaton#45).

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
- `ANSI/NISO Z39.88-2004`, `ANSI/UL 94-2023`, `ANSI/ASHRAE 90.1-2019` name
  co-publishers whose flavors do not exist yet: skipped, not found. When a
  developer's data lands, its flavor answers through the same fall-through
  with no re-plumbing.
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

## Data sources (relaton#45 plan)

Per the plan the owner agreed to: build the data per accredited developer
instead of from the webstore — NISO through Crossref, X9, and so on — once
each source is settled. ANSI's own collection access (API or allowlist)
would re-point the flavor at the webstore.

## Known gap: ANSI X9 (X9.62-2005)

`ANSI X9.62-2005` is an X9 (ASC X9) accredited-developer standard, not an
IEEE-administered ANSI series, so the default IEEE fall-through returns nil.
There is no X9 catalogue in any `relaton-data-*` repo (no
`relaton-data-ansi` data repo exists), and `webstore.ansi.org` answers a
script with HTTP 403. Consequently `ANSI X9.62-2005` parses
(`Pubid::Ansi`: number `X9.62`, year `2005`) and routes to this flavor, but
resolves to nil until an X9 machine-readable source lands (relaton#45,
step 3). The spec-pdf-core reference stays unresolved until then.
