# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A single Ruby gem, **`relaton`** — bibliographic references to technical
standards (ISO, IEC, IETF, NIST, IEEE, …). It bundles every standards-body
"flavor" in one gem: the `Relaton::Db` API (registry, cache), the shared model
layer, and ~29 flavor plugins. Flavor code is **loaded lazily**: each flavor
namespace (`Relaton::Iso`, `Relaton::Gb`, …) is a `Relaton::LazyFlavor` module
whose file loads on the first constant or module method used, so `require
"relaton"` and using `Relaton::Db` does not load every flavor at startup.

`relaton-cli` ships **inside this gem** (`lib/relaton/cli` — commands,
convertors, the Liquid templates, the committed frontend dist, the `relaton`
executable), as does the citation renderer (`lib/relaton/render`). There are
no separate gems and no `gems/` directory.

> History: this repo was previously a monorepo of ~35 separate gems under
> `gems/`, assembled into one gem at build time. It was then **collapsed into
> a single gem** (one gemspec, one `lib/` tree, one `VERSION`), and the
> `relaton-cli`/`relaton-render` compatibility shells were removed — consumers
> depend on `relaton` alone. The per-gem upstream repos are snapshots; this
> repo is canonical.

## Layout

```
relaton.gemspec          # the one gemspec (union of all flavors' external deps)
lib/
├── relaton.rb           # entry point: lazy flavor modules, then require relaton/db
├── relaton-render.rb    # render umbrella (shims lib/relaton/render.rb)
└── relaton/
    ├── version.rb       # Relaton::VERSION — the single source of truth
    ├── db.rb, db/       # Relaton::Db API: registry, cache, workers pool
    ├── core/ bib/ index/ logger/   # shared infrastructure
    ├── cli/             # the CLI (commands, convertors, frontend/) + bin/relaton
    ├── render/          # the citation renderer (ISO 690 engine + styles)
    └── iso/ iec/ ietf/ … 3gpp/     # ~29 flavor plugins (Relaton::Iso, …)
spec/<flavor>/           # each flavor's spec suite (self-contained; see Testing)
docs/                    # per-component architecture notes (docs/<name>.md)
grammar/                 # shared RelaxNG test schemas (test-only, not shipped)
```

## Common commands

```sh
bundle install
bundle exec rake spec              # run every flavor's spec suite
bundle exec rake spec:iso          # run one flavor's suite
bundle exec rake build             # build the relaton gem into pkg/
bundle exec rake build_all         # build relaton (+ the cli frontend)
```

## Architecture: what's non-obvious

**Lazy registry.** `Relaton::Db::Registry#register_gems` requires only each
flavor's lightweight `relaton/<flavor>/processor` file — never the heavy flavor
top-level. A processor's class body references just `Relaton::Core::Processor`;
all flavor-heavy code (models, external deps) is lazy-`require_relative`d inside
its methods (`get`/`from_xml`/`from_yaml`/`grammar_hash`/`remove_index_file`).
So building a `Db` loads almost nothing. **Invariant:** any processor method
that touches a flavor constant (`INDEXFILE`, `Util`, a model class, `Digest`, …)
MUST `require_relative "../<flavor>"` (or the specific file) first — otherwise it
NameErrors on the cold path (reachable via `Db#fetch` → `Cache.grammar_hash` and
`Db#clear` → `remove_index_file`). `spec/relaton/lazy_loading_spec.rb` guards this.

**Lazy flavor entry.** `lib/relaton.rb` lists each flavor in `FLAVOR_PATHS`
(3gpp → `ThreeGpp`) and builds a lazy namespace module (`Relaton::LazyFlavor`)
for it. A processor file reopens that module to define `Processor` without
loading the flavor's model tree (`relaton#1014`); the first missing constant
(`Relaton::Iso::Bibliography`) or module method (`Relaton::Iso.grammar_hash`)
requires `relaton/<flavor>`. When adding a flavor, add it to `FLAVOR_PATHS`
here and to `Db::Registry::SUPPORTED_GEMS`.

**SDO org/logo store (`Relaton::Sdo`).** A **non-flavor** lazy component
(`lib/relaton/sdo/`, autoloaded like the flavors) that answers metanorma#346
(central logo store) and relaton-db#132 (abbreviation → org name). Public entry
point `Relaton.organization("ISO")` (delegates to `Sdo::Store.instance`, mirroring
the `Relaton.prefix_flavor` idiom) returns an org with `name`/`name(lang)` and
`logo_query`/`logo` over logo variants keyed by style/format/size. It has **no
processor and no `Db::Registry` entry** — consistent with the scope note in
`docs/db.md` (org metadata stays out of the processors). It fetches
a single `index.yaml` manifest from the `relaton-data-sdo` data repo and caches it
under `~/.relaton/sdo` (reusing `Relaton::Index::FileStorage`). See
`docs/sdo.md`.

**`Index::FileStorage#write` must be a binary write.** It caches raw `Net::HTTP`
bodies, which are `ASCII-8BIT` strings; it uses `File.binwrite` (not
`File.write(..., encoding: "UTF-8")`, which would *transcode* ASCII-8BIT→UTF-8 and
raise `Encoding::UndefinedConversionError` on any non-ASCII byte — e.g. the `\xC3`
in a French/Cyrillic org name). `read` decodes back as UTF-8, so a byte-verbatim
write round-trips for both ASCII and UTF-8 content. This was latent until
`Relaton::Sdo` cached the first index with non-ASCII names; don't reintroduce an
`encoding:` transcode on write.

**Pages shard client (relaton#189, W3C pilot).** `Relaton::Index.find_or_create`
takes `pages_url:` in place of `url:`; the `Type` then reads the data repo's Pages
machine index (`index/manifest.json` + one `index/shard-NNNNN.json`) through
`Relaton::Index::ShardSource`, in memory for 24 h, with no disk cache and **no
fallback** to the `index-vN.zip` — a transport failure raises
`Relaton::RequestError`, a shard 404 is "not found". W3C piloted it; every
indexed flavor's consumer now passes its `PAGES_URL` constant, except JIS, NIST
and Plateau, which still read the zip until their Pages sites publish a
manifest. (A flavor may still scrape when the index has no record, as OMG does,
but never falls back to the zip.) See `docs/index.md`.

**`relaton index` never drops a document silently.** A document whose
primary docid pubid cannot parse, with no committed-index row, cannot be
in the machine index. `IndexSiteGenerator#report_unindexed` lists those
documents in a GitHub issue in the data repo (`Documents missing from the
machine index`, through `Logger::Channels::GhIssue`, as the ISO crawler
reports its unparseable ids), and the build publishes the rest. It raises
`Relaton::IndexBuildError` only when it cannot report: no
`GITHUB_REPOSITORY`/`GITHUB_TOKEN`, or GitHub refuses (so a local run
fails). The relaton-data-ieee deploy failed on 19 old-crawl ids when the
raise was unconditional. relaton/support's `data-deploy.yml` must give
the index step `issues: write` and `GITHUB_TOKEN`. The IEEE crawler has
the same rule one step earlier: a record that gets no id at all is
skipped, and `RawbibIdParser.unexpected_miss?` decides whether that is a
crawl error (reported through `report_errors`) or a known miss
(`NOT_A_DESIGNATION`, a category `stdnumber`). Add a record to
`NOT_A_DESIGNATION` only with an issue that tracks it
(relaton-data-ieee#11). See `docs/ieee.md`. Before reporting a row, the
machine index asks the flavor's own router (`index_route`, e.g.
`Relaton::Bsi.index_route`, which tries the reseller families' grammars in
the crawler adapter's order): the BSI dataset resells other publishers'
standards under their own designations (`ASME A17.5:2011/CSA B44.1-11`,
relaton-data-bsi#2 / #4), and the committed index keeps only one row per
id where catalogue duplicates share one. A flavor without an `index_route`
leaves its index untouched. A flavor may also declare `index_exceptions`
(a frozen Array of exact printed docids; `Relaton::Bsi` lists the
catalogue products that are not standards at all, owner-approved in
pubid-grammar#226): such rows are left out of the machine index with
`excluded` set and never counted in `skipped_count` or reported.

**The `Db` cache is keyed by pubid (relaton#189 item 2, #204).** `Db::Cache`
is an index on two `Lutaml::Store` `FileSystem` stores (`<dir>/v2/{rows,docs}`),
bucketed by `<flavor>/<root number>`, with no string-derived file names and no
redirect entries: a query row and the fetched document's own row point to one
file. The key is `Core::Processor#cache_key` — the reference parsed **as
written** by the routed flavor's pubid class, with `year`/`all_parts` folded
in; the publication date range is not in it. **Only canonical references are
accepted:** relaton does not rewrite `I-D.…`, `BIPM Metrologia …`, a W3C URL,
`NIST … (IPD)` and the like any more, so `Db#fetch` raises for them (the
published data carries canonical ids only). An old cache is moved
to `<dir>-v1.bak`, never deleted. The `lutaml ~> 0.12.23` floor carries
`Lutaml::Store`, whose adapter has thread/process exclusion
(lutaml/lutaml-store#17). **`Lutaml::Store` is the only storage layer
(relaton#548):** no file beside the stores (the v1
import marker is the rows key `_v1_imported`), no path built from a key, and
no lock of the cache's own. `spec/relaton/lutaml_store_native_spec.rb` guards
it, with an allowlist of the methods that may do raw IO. See
`docs/db.md`.

**`relaton/yaml_engine` selects the YAML engine, and only it loads
`lutaml/store`.** When `lutaml/store` loads, it changes the lutaml-model YAML
adapter to Psych for the whole process. The engine thus depended on the entry
point: `relaton/sae` alone wrote with yeptris, and all of `relaton` wrote with
Psych, so the crawler and the check of relaton-data-sae wrote different YAML.
`lib/relaton/yaml_engine.rb` loads the store first and then selects `:yeptris`;
the opposite order loses the selection. Load this file where code needs the
store, and never write `require "lutaml/store"` in another `lib/` file. In a
non-main Ractor the yeptris adapter writes with Psych (a lutaml limit), so
write data files in the main Ractor. The setting selects the engine, not its
output style, which a new yeptris version can change.
`spec/relaton/yaml_engine_spec.rb` guards this.

**`relaton collection` rides `Lutaml::Store` too (relaton#549).**
`Relaton::Cli::CollectionStore` keeps the collections in one `FileSystem`
store under `<dir>/v2/` (`~/.relaton/collections` or `--dir`), keyed by the
collection name, under the same rules as the `Db` cache. `fetch`/`import`
add an item through `update`, never a read and a separate write. The flat
files an older relaton wrote are moved once to `<dir>-v1.bak/`. Don't put a
`YAML.load_file`/`File.write` on a collection back in
`subcommand_collection.rb`: `spec/cli/relaton/cli/collection_store_spec.rb`
guards it with a raw-IO allowlist. **The collection model rides lutaml-model
(relaton#459):** `Relaton::Bibcollection` is a plain data class, and
`Relaton::CollectionXml` is its lutaml-model XML mapper (`model
Bibcollection`, as `Bib::Item` maps `Bib::ItemData`). The model is not a
`Serializable` itself: `Serializable` already defines `doctype` (the
`<!DOCTYPE>`), and that clashes with the collection's own `doctype`. It reads a collection in any namespace and writes it in
`https://open.ribose.com/relaton-xml`. An item has no type discriminator and
a flavor's class, so `relation` uses custom `with:` methods that put each
item's own `to_xml` into the tree as an `XmlRawFragment`. Don't copy an item
element by element into lutaml's data model instead: that loses foreign
namespaces (MathML, `xlink:`, `xml:lang`) and comments. The fragment parser
cannot read an HTML entity (`&nbsp;`), so `XmlTree.escape` escapes its `&`. Don't put Nokogiri XPath or string-joined XML back in
`bibcollection.rb`/`collection_xml.rb`; `spec/cli/relaton/bibcollection_spec.rb`
guards it. `RelatonFile` extract/concatenate (relaton#580) find the
`bibdata`/`rfc` element with Moxml, by local name, and hand its XML string
on; `element_xml` declares the namespaces again on the element, because
Moxml's `to_xml` of a sub-element drops its ancestors' declarations, and a
file Moxml cannot parse is skipped. `relaton_file_spec.rb` guards it.
`Cli.parse_xml` (relaton#581) takes a String: Moxml finds the first
`docidentifier` by local name to pick the processor, and lutaml-model gets
a **namespace-free copy** of the tree (`without_namespaces`). Don't hand it
the namespaced string: the mappings skip a prefixed element, and
lutaml-model 0.8.175 raises on a `relation/bibitem` in a default namespace
(it calls `mappings_for` on `Bib::ItemData`). Moxml cannot drop a namespace
in place, so the copy is built node by node: an attribute in no namespace
wins over a prefixed one of the same local name, and an undeclared entity
reference (`&nbsp;`) stays as escaped text, as `XmlTree.escape` does.
`parse_xml_spec.rb` guards it.

**A stale cache row is served, not deleted, when the network fails
(relaton#536).** `Db` expires a row only **after** a refetch answers:
`new_bib_entry` hands a stale entry to `fetch_entry` as `stale:`, and a
`Relaton::RequestError` then answers the stale document with a warning. The
cache-only path (`fetch_db`) never expires, and reads local, then global.
Don't put an `expire` back in front of the read: it deletes the local
store's only copy before the fetch that might fail. Offline mode
(`Db.configuration.offline`, `RELATON_OFFLINE=1`) runs `fetch`/`fetch_std`
cache-only and raises `Relaton::NotInLocalStoreError` on a miss; explicit
`fetch_db` still answers nil. See `docs/db.md`.

**The api.relaton.org tier is the default lookup path and authoritative only
on an explicit dataset negative (relaton#535, relaton#843, relaton#990).** With `Db.configuration.use_api` (default **on**;
`RELATON_USE_API` naming an off value — 0/false/no/off — turns it off; the
CLI's `--api` / `--no-api` sets it for one run; the specs set
`RELATON_USE_API=0` at load, since a reset configuration reads the environment
again), `Db#fetch_doc` asks `Db::ApiResolver`
(`GET /v3/documents/<cache key>`, Relaton YAML through the flavor's
`from_yaml`) before the flavor's `get`. Every API outcome other than a
readable 200 falls back to the flavor — a 404 is not a not-found — and a 200
is kept only when the item's own cache key equals the query key: the API has
no undated/all-parts logic (`ISO 19115-1` answers the 2014 record). Keep the
hook in `fetch_doc`, so the cache write, the stale fallback and offline mode
stay the ones a flavor fetch gets. An API answer's `ETag` is kept on its
cache rows, and a stale row revalidates with `If-None-Match`; on a `304`
the document is stored again with today's `fetched` (the row's `fetched`
comes from the document, so never touch the row alone). See `docs/db.md`.

**A remote namespace is asked by the server's key, and is eligible through it
(relaton#910).** `Core::Processor#remote_key` (nil on the base class) is the
key agreement with the shared remote cache: `Relaton::Doi::Processor` answers
`Relaton::Doi::Key.key(ref)`, the mirror of the API's `canonicalizeRemoteKey`
(`relaton-api-js`, `src/remote/keys.ts` — `doi:<lower-cased DOI>`, one key for
the `doi:` scheme in any case, the doi.org/dx.doi.org URLs and the bare form).
`ApiResolver` builds its request path from it, and `Db#api_answer` asks the API
when the flavor answers one **even with no pubid cache key** (`doi:10.1002/x?utm…
` and `doi: 10.1002/x` have none, so they used to skip the tier and go straight
to Crossref). The **local** store still keys a DOI as `Pubid::Doi` does, case
and all: the remote key names the shared entry, not the local row — which is
also why an answer's identity is checked against the remote key of its own
docid (`Db#api_identity?`), not against the pubid. A new remote namespace is a
new `remote_key` override, not a change to the tier. The API's own markers are
data, never a miss: `X-Relaton-Cache: negative` falls back and writes no local
`not_found` row (an upstream miss must not outlive the TTL the API gave it),
`X-Relaton-Cache: stale` answers with a warning, and a 503's `Retry-After` is
kept per host in a Context slot (`ApiResolver::BACKOFF`) so the tier is skipped
until it passes. **A 404 that carries the dataset horizon is the exception:** a
`X-Relaton-Negative: authoritative` 404 (relaton-api-js#354, key dated and its
edition year before the flavor's `last_modified` year) is read by
`ApiResolver` as a `Negative`; for a processor whose `authoritative_negative?`
is true (GB first) and a dated key, `Db#api_answer` sets `api[:final_miss]`,
`Db#fetch_doc` skips `processor.get`, and `fetch_entry` caches the not-found
row for the normal 60 days. A `provisional` negative, an undated key, an API
without the headers, and every non-opted flavor still fall back. `Db#check_date_range`
also caches a ranged miss as `NotFound` under the range-qualified key (expired
negatives are refetched; ranged documents never expire).

**The global API client and CLI surface (relaton#844).**
`Relaton::ApiClient` (`lib/relaton/api_client.rb`, autoloaded from
`relaton.rb` and `relaton/db.rb`) covers every api.relaton.org endpoint:
`document` negotiates JSON/YAML/Relaton XML with the `Accept` header (plus
`?format=`), `validate` negotiates JSON or markdown, and `each_page` follows
the `next_cursor` of every cursor-paged endpoint (`v3/documents`,
`v3/search`, `v3/documents/keys`, `v3/resolve`). The CLI exposes them as `search`,
`resolve`, `documents`, `document`, `facets`, `keys`, `realizations`,
`timeline`, `graph`, `chain`, `cite`, `validate`, `flavors`, `status`,
`collections` and `api` (raw path); list commands take `--limit`/`--cursor`
and `--all` (client-side page merge), and `--format json|yaml|table`. A
top-level `collection` command would shadow the `collection SUBCOMMAND` route,
so manifest/entry live on `collections NAME [KEY]`. See `docs/db.md`.

**Routing is parse-first (relaton#205).** `Registry#route` is the one routing
rule for `Db`: a pubid parse routes by class ancestry only when it is the
parsing flavor's own **exact** parse (it renders the reference back, and the
flavor claims the reference by a prefix) — `Pubid.parse` otherwise reads
`ATN5014` as IEC and `ISO REF` as IEC. A co-published identifier routes to the
co-publisher its printed form names first (`ISO/IEC …` → ISO; there is no
canonical form, pubid#469); when that flavor has no record, `Db` asks the
co-publishers' flavors in the order the parsed pubid holds them, each with its
own parse and cache (`Db#copublisher_fetch`). Everything else falls back to the prefix regex
(`class_by_ref`), and a reference nothing recognizes raises
`Relaton::UnknownReferenceError`. Error classes: `Relaton::Error` is the base of
`RequestError` (retried by `Db#net_retry`) and `UnknownReferenceError`
(relaton-cli logs it and returns no document). See `docs/db.md`.

**SAE reads Crossref, not sae.org (relaton-sae#1).** sae.org answers a script
with a CAPTCHA, so `Relaton::Sae::DataFetcher` (`fetch-data sae-crossref`)
crawls SAE's Crossref deposits (prefix `10.4271`, type `standard`, one DOI per
edition: `10.4271/j3016_202104`) through `Relaton::Doi::Parser` into the
`relaton-data-sae` repo and a pubid `index-v2`. The primary docidentifier is
SAE's own edition code as SAE prints it (`SAE J3016_202104`,
`SAE AMS-QQ-A-250/4B`). The index needs pubid >= 2.0.9 (pubid#665: month,
part, revision, amendment), and the gemspec floors it there. See
`docs/sae.md`.

**EU acts are keyed by ELI, never by CELEX (relaton#44).** `Relaton::Eu`
(`EU Regulation 1227/2011`, `Pubid::Eu`, pubid >= 2.0.46) crawls the
Publications Office CELLAR SPARQL endpoint (`fetch-data eu-cellar`) into
`relaton-data-eu` with a pubid `index-v2`, the SAE shape. A CELEX sequence
number is CELLAR's own and is not always the act number (ECB decision
`2016/245` is CELEX `32016D0002`), so `Eu::Parser` takes the act from the
ELI, hands pubid the ELI unchanged (pubid 2.0.46 reads the subtype,
`reg_impl`, `dec_del`, …; it is in the index row and not in `==`),
and reads the print order from the title; don't derive the act from the
CELEX or call `Pubid::Eu#to_celex` on a lookup path. `eu-cellar-updates`
reads only the works changed since `cellar-since.txt` (`cmr:lastModificationDate`,
seven days of overlap, because CELLAR's replicas differ in age) into the
existing index and refuses `prune: true`; it
cannot see a deleted work, so the full `eu-cellar` crawl must still run. A
`COUNT` that agrees with the rows does not prove that a year is complete (both
can come from one incomplete replica), so before a prune the full crawl looks
up the CELEX of each unwritten file (`Cellar#each_celex_row`, 20 attempts);
do not remove that step. In `Cellar::QUERY`,
keep the query text ASCII (Virtuoso turns a non-ASCII character into `?`;
the titles of every language are joined with the ASCII `Cellar::TITLE_SEP`),
and write a property with a hyphen as a full IRI: Virtuoso misreads
`cdm:resource_legal_date_entry-into-force` and answers wrong dates. There is
no EU grammar; items are plain `Bib::ItemData`, validated against
`grammar/biblio-compile.rng`. See `docs/eu.md`.

**A DOI goes to its registration agency (relaton#577, relaton-doi#20).**
`Relaton::Doi.get` (what `Processor#get` calls) asks `doi.org/ra/<doi>` which
agency holds the DOI, then calls `Crossref.get` or `Datacite.get`
(`api.datacite.org`, mapped by `DataciteParser` to a generic `Bib::ItemData`); a
DOI with no agency, or another agency's, answers nil with a log line. The lookup
must fail loud: `Doi::Http.get_json` answers nil only on a 404 and otherwise
raises `Relaton::RequestError` after two retries — a silent fall-back to Crossref
would cache a DataCite DOI as not found. See `docs/doi.md`.

**arXiv is a live-API flavor with no data repo (relaton#42).**
`Relaton::Arxiv` reads `export.arxiv.org/api/query?id_list=<id>` (Atom) and
keys on `Pubid::Arxiv` (pubid >= 2.0.44, which the gemspec floors).
`Pubid.parse` routes `arXiv:` case-sensitively, so the prefix regex routes
`arxiv:` and `Processor#cache_pubid` calls `Pubid::Arxiv.parse`. The year
option is never folded into the key: an arXiv id's year and month are
identity. A feed with no entry is a miss; any other failure raises
`Relaton::RequestError`. See `docs/arxiv.md`.

**Crawl politeness lives in `core`, bindings live in the flavor.** Two shared
components under `lib/relaton/core/` carry the "don't get banned, don't burn the
CI job" logic that more than one crawler needs: **`Pacer`** (one shared request
pacer — the pool between them starts at most one request per `gap`, with the
host's own latency counting *toward* the gap rather than being added to it) and
**`Governor`** (one pool-wide rate-limit cooldown that escalates per round and
latches a give-up, so a banned crawl fails fast). A flavor subclasses `Governor`
and supplies only `THROTTLE_ERRORS`/`.throttle?` and `ENV_PREFIX`; see
`Relaton::W3c::Governor` and `Relaton::Itu::Governor`. A governor alone does not
prevent a ban; it only reacts to one. When the host publishes a limit, pace
under it: W3C (`SafeRealize.pacer`, `RELATON_W3C_GAP`, 0.12 s against
api.w3.org's 6000 requests / 10 min) was banned on three of six days in
2026-11 with only a worker-count limit and the governor. Do **not** confuse either
with `Core::WorkersPool` (runtime search only, no per-worker resources) or with
`Relaton::Cie::DataFetcher::Pacing`, whose gap is deliberately *per worker*.

**External and internal identifier forms (relaton#49).**
`Bib::Docidentifier#to_s(form: nil)` is the one `to_s` for every docidentifier
(ISO, IEC, CCSDS, BSI and NIST each had an identical `content.to_s` copy; a
plain `Bib::Docidentifier` had none and printed the object). With no `form` it
answers the stored content, and it must stay that way: the NIST and CCSDS
`content=` setters store `to_s`. `form: :external` gives the identifier with
its publisher (`IETF RFC 8341`, `BSI PAS 2031:2019`), and `form: :internal`
gives the form an SDO uses to cite its own documents (`SP 800-113` for
`NIST SP 800-113`, `Internet-Draft draft-…`). There is no item-level method:
the issue's proposed `item.identifier(:internal)` was dropped, and a caller
picks the docidentifier. **pubid does the render, relaton keeps the policy.**
The policy is `Bib::Docidentifier::FORM_PUBID`, docidentifier `type` → pubid
flavor (`NIST`, `BIPM`, `IETF`, `Internet-Draft`, `BSI`); for those types the
docidentifier's `#pubid` (or, on a plain `Bib::Docidentifier`, a parse of its
content) renders with `to_s(with_publisher: form == :external)` (pubid#620),
and pubid decides per identifier (`BS EN ISO 8848:2021` and `CGPM RES (1889)`
are the same in both forms). Every other type, and content pubid cannot parse,
answers the stored content for both forms — a type is in the table only when
its SDO drops the publisher, since pubid would also drop `ISO` from an ISO id.
The stored data is unchanged: IETF and BSI still store no prefix, and the
external form adds it at render time. Not done: the issue wants BIPM
committee ids other than CGPM/CIPM (`CCQM …`) prefixed with `BIPM`, and
`Pubid::Bipm` renders them unchanged. **Keep the policy keyed
on `type`, not on a flavor class:** a relation's nested item is a plain
`Bib::ItemData`, and a BIPM `Docidentifier` subclass was tried and dropped —
the BIPM parsers build `Bib::Docidentifier`, and lutaml's YAML serializer
rejects a parent-class value in a subclass-typed collection
(`IncorrectModelError`). (`with_publisher:` is in every pubid release the gemspec allows.)

**The Adobe dotted version floors pubid at 2.0.50 (relaton#601).** The
published Adobe index keys 12 rows on the dotted publication version
(`Adobe Publication pdf-reference-1.7`, pubid#770), which pubid parses from
2.0.50. On an older runtime those rows answer "not found". The
`relaton.gemspec` floor (`~> 2.0.64`) keeps
this floor; a local
lock keeps an older pubid until `bundle update pubid`.
`spec/adobe/relaton/adobe/corpus_spec.rb` (the PDF Association acceptance
list) is the guard. See `docs/adobe.md`.

**Single `VERSION`.** `lib/relaton/version.rb` defines `Relaton::VERSION` — the
one version constant. There are **no** per-flavor `version.rb` files or
`Relaton::<Flavor>::VERSION` constants anymore: since this is one gem they'd all
be identical to `Relaton::VERSION`, so they were removed. Each flavor's
`grammar_hash` hashes `Relaton::VERSION` directly (`Digest::MD5.hexdigest
Relaton::VERSION`) for cache invalidation; bumping `Relaton::VERSION` re-stamps
them all. (`Relaton::Db::VERSION` in `lib/relaton/db/version.rb` is a separate,
independently-set constant, not part of this scheme.) **relaton-cli follows the
same source of truth:** its `Relaton::Cli::VERSION` is `Relaton::VERSION` (its
`version.rb` requires and re-exports it, and `lib/relaton/cli` ships inside the
one gem — the released `relaton-cli` rubygems artifact is the frozen
compatibility shell (see **Releasing**), not this code.

**Shared test grammars in `grammar/`.** The RelaxNG schemas specs validate XML
against live in one top-level `grammar/` (deduped from the old per-gem
`spec/schemas/`). Specs reference them as `Jing.new "../../grammar/<flavor>-compile.rng"`
(relative to the spec's CWD, which is `spec/<flavor>/` — two levels under root,
so `../../grammar` resolves to repo root). Co-located schemas keep the RelaxNG
`<include href="...">` chains working. Test-only; not in the gemspec.
The `.rng` files are generated from `relaton-models`. Do not edit them by hand:
the `grammar` workflow runs `rake grammar:check` and fails on a difference. To
change a grammar, change it in `relaton-models`, write the new commit SHA in
`grammar/UPSTREAM`, and run `rake grammar:sync`. Both tasks need Java and the
network; the spec suites need neither. A flavor with no model in
`relaton-models` (`evs`, `sae`) validates against `biblio-compile.rng`.
The `grammar-nightly` workflow compiles `relaton-models` `main` into
`tmp/relaton-models` (`rake grammar:nightly[dir]`), runs the suites against it
through `RELATON_GRAMMAR_DIR`, and opens or updates one issue when an
incompatible change makes the suites fail. `Relaxng.grammar_path` reads that
directory in the suite's `Relaxng.new` paths and in the specs that read a
grammar file directly.

**relaton-cli ships here.** The CLI lives at `lib/relaton/cli` (with the
`relaton` binstub at `bin/relaton`), `spec/cli` runs under the root bundle,
and the frontend dist is committed at `lib/relaton/cli/frontend/dist`
(`rake spec:build_frontend` refreshes it — see the frontend paragraph under
Releasing). Don't reintroduce a separate gem or a `gems/` directory; a stray
`gems/` path in docs or comments is monorepo-era rot.

**JCGM flavor & the pubid pin.** `Relaton::Jcgm` (`lib/relaton/jcgm/`) is a
pubid-backed flavor split out of BIPM (JCGM records moved to their own
`relaton-data-jcgm` repo, stored as `_type: pubid:jcgm:{guide,gum-guide,amendment,
corrigendum,meeting}`). The gemspec first floored `pubid` at `>= 2.0.1, < 2.1`
(it is `~> 2.0.25` now; the gemspec comment lists each raise): 2.0.0 final ships the old emission-1 parse artifacts, which break under
parsanol >= 1.3.110, and 2.0.1 is the first final release without that
defect (the Gemfiles pin the exact version the rawbib fixtures reconcile
against). The floor was first `~> 2.0.0.pre.alpha.13` (JCGM meetings and the flattened
compact `to_hash`, BIPM/ETSI/CIE/ITU/IEEE/IANA/IETF/GOST index shapes,
`subset_strict`). Its `lib/` is identical to the pubid `main` that built the
published `relaton-data-*` indexes.
A pubid whose `to_hash` differs from the one that built an index makes
`Relaton::Index` reject the whole index, so bump the pin in step with the data
repos. See `docs/jcgm.md`.

**No `json` pin — the W3C stack parses with yeptris.** json 3.0.0 made the
`JSON.parse` options keyword-only, and Faraday's JSON response middleware parses
positionally (`::JSON.parse(body, @parser_options || {})`) — that middleware used
to force this gemspec to hold `json < 3`. It is gone from both stacks we own:
lutaml-hal parses JSON bodies itself in `Client#parse_json_body` (yeptris's
strict RFC 8259 surface, same bare-type content-type matcher, lutaml-hal#25/#26),
and w3c_api's injected connection carries only retry + redirects (w3c-api#26).
Relaton's own JSON call sites keep the stdlib-agnostic `json` usage unchanged.
`spec/w3c/relaton/w3c/faraday_json_spec.rb` guards the removal: if either stack
installs the JSON middleware again, or the parameterized content-type split
drifts, that spec fails under json 3 with one legible message. The Gemfile rides
lutaml-hal and w3c_api from git until their next releases carry the change.

**`parsanol` constraints live in `relaton.gemspec`, not only in the
`Gemfile`.** A Gemfile pin does not reach a dependent bundle, and the
`relaton-data-*` crawlers bundle relaton and pubid from git with no lock. On
2026-10-27 a Gemfile-only pin let them resolve parsanol 1.3.111, whose v2
named-tree dialect made pubid parse a digit run as a per-atom list, and they
published Pages indexes whose rows were parse trees (3gpp, iana, ieee, itu,
itu-r, oiml at least): the crc32 shard key was wrong and no lookup matched
(relaton-itu#64). **A constraint the data repos must obey belongs in the
gemspec.** The gemspec now reads `~> 1.3.129`. Two parsanol waves shaped it:
1.3.127 added a bind-coverage check for parsanol-ruby#427 (BS 9113 raw-bound
captures) that looks for each capture's *name* among the bound keys instead
of the binding's path leaf, so a capture bound under another name raises
`Parsanol::PARG::BindError` — every `Pubid::Oiml.parse` (`doc_number` →
`number`) reddened all of `spec/oiml` and the OIML routing example in
`spec/relaton/registry_spec.rb` (those specs are the guard; the former
`spec/relaton/parsanol_dialect_spec.rb` was deleted in `38dd4b511`), and an
interim `< 1.3.127` cap held the window. 1.3.129 fixed the binding
resolution (parsanol-ruby#435) and dropped artifact edition 1, so the floor
names the fixed line and the cap is lifted (relaton#439). Fresh resolutions
of the old `~> 1.3.124` floor picked up the broken 1.3.127/1.3.128 — a
floor must name the line the suite actually verifies.

**Stale-pubid-lock trap.** `Gemfile.lock` is gitignored, so the installed pubid
is whatever a past `bundle install` froze. A lock left behind by an earlier
session (for example one locked to an older git ref or release)
keeps reproducing *old* pubid rendering, producing spec failures that don't
reproduce on CI (which resolves fresh). Before diagnosing any pubid-shaped
rendering failure, check the locked pubid (`grep -n "^    pubid (" Gemfile.lock`)
against the `Gemfile` pin (when the `Gemfile` pins pubid by git `ref:`, the
lock's `revision:` must equal that ref; otherwise a `pubid.git` source is
stale too) and
run **`bundle update pubid`** (not `bundle install`). Only after that is a failure worth treating as a code bug.

**WES lives in the JIS flavor (relaton-jis#18).** Webdesk sells the Japan
Welding Engineering Society's WES standards next to JIS, so `Relaton::Jis`
routes `WES` (`@defaultprefix`), crawls them and indexes them in the same
`relaton-data-jis` `index-v2`. Two Webdesk facts shape `DataFetcher`. First,
the server keeps **one open list in the session**: the list page
`W11M0070/index` and its `getAddList` paging read whichever list was opened
last, and `getAddList` ignores its `search_type`. So `LISTS` (the JIS search,
then the JWES group list `W11S0260/getSearchAllListByLink?dantai_cd=JWES`)
are read one after the other, and the 10-minute session refresh opens the
*current* list again. **The session is the `PHPSESSID` cookie** the opening
answer sets, and `Core::HttpAgent` keeps no cookie jar, so `#keep_session`
carries it by hand: a session-less request gets the list page empty and pages
another list (relaton#927). Second, `relaton-data-jis` crawls with
`DataFetcher.fetch(prune: true)`: it keeps `data/`, and `prune_unwritten`
then deletes each file the run did not write. So a list that does not open,
or a page that does not come after 5 tries (`get_next_page`), **raises**
`Relaton::Jis::Error` before the prune, and the job publishes nothing. A
document that does not fetch after 5 tries makes `prune_unwritten` delete
nothing for that run. `save_doc` must call `record_written`: before it did,
every crawl logged `prune skipped: 0/21612 written`, and withdrawn documents
stayed in `data/`. A WES page names no drafting body: the scraper makes JWES
the author and publisher (and skips the `editorialgroup` check), and the docidentifier type `WES`. The JIS grammar requires a
doctype and has no WES value, so a WES record takes the JIS value of its form.
pubid reads all 104 live WES ids from 2.0.25 (pubid#716), and the gemspec
floors it there: on an older pubid, 14 of them (`WES 1112(E):2022`,
`WES TR …`, `WES TS …`) do not parse, and the crawl writes them to `data/`
but leaves them out of the index. `spec/jis` parses those 14 ids.

**The default logger keeps `:info` off the screen (metanorma#1642).**
`Logger::Configuration` creates `:default` (`$stderr`) at warn/error/fatal;
`RELATON_LOG_LEVEL` names its lowest level, and the CLI adds or removes
`:info` with `-v`. The flavors' `Util.info "Fetching …"`/`"Found: …"` stay
at `:info`: don't move them to `:debug` or delete them, because
metanorma-standoc adds its own `:info` JSON logger and reads the `Found:`
entries into the metanorma log. A message the user must act on goes to
`:warn`: the corrupt/invalid-index and SQLite-fallback messages of
`Index::FileIO` and `Db`'s cached not-found hint. The "no recognised
prefix" hint stays at `:info`: documents cite local references
(`Smith 2020`) that would flood the screen. `spec/spec_helper.rb` sets
`RELATON_LOG_LEVEL=info` (unless the caller set it), so the flavor suites
still assert the INFO lines; the CLI suite has its own helper and runs at
the real default. See `docs/logger.md`.

**Ractor safety is a Context architecture (`docs/ractor.md`).** State is in
one of two tiers. *Global read-only* data is a load-time constant,
deep-frozen and shareable (`SCHEMA_VERSIONS`, the stdlib severity table,
`SUPPORTED_GEMS`, the i18n tables, every flavor's `PAGES_URL`/`INDEXFILE`,
`Doctype::TYPES`, the Db cache components, `Context::SEALABLE`) — every Ractor
reads the same objects. Declare one with the gem's helper,
`Shareable.deep_freeze(...)` (`lib/relaton/shareable.rb`), or `.freeze` on a
String literal: `.freeze` alone is not shareable when the elements are mutable
literals, and a worker reading an unshareable constant raises
`Ractor::IsolationError`. A table of Procs is never tier 1 (a Proc is never
shareable) — it is a Context slot, except the two `Bib::ItemShared`
model-declaration lambdas, read in the main Ractor only.
Everything mutable or with identity — configuration, the flavor registry,
index pool, file locks, parse memos, the lazy singletons — is *Context*:
`Relaton::Context.current.fetch(:slot) { build }`, one Context per Ractor,
never shared implicitly. Never memoize gem state in a class/module instance
variable or a class variable (a non-main Ractor raises
`Ractor::IsolationError`), never hand a mutable object to `Ractor.new`, and
never `instance_variable_set` a reset — owners expose `reset_configuration!`
/ `reset_pool!` / `reset!` seams. Main-Ractor configuration does **not**
propagate to workers: the explicit, safe channel is
`snapshot = Relaton::Context.seal` → `Ractor.new(snapshot) { |s|
Relaton::Context.adopt(s) }` (only the plain-value config slots are sealed;
the worker gets mutable copies). **Main-Ractor loading does not propagate
either: call `Relaton.prepare!` in the main Ractor before spawning.** A
non-main Ractor never loads gem code — no `require` from a worker (it runs,
but the objects it creates belong to that worker and every Ractor reading
them raises; the flavor's lazy load is then spent for the whole process) and no
`autoload` or unloaded lazy flavor left pending. `Relaton.prepare!` loads each
flavor's `Core::Processor#runtime_requires`, forces the pending autoloads and
the lazy flavor modules, and requires `pubid`; `Relaton.prepare!(:iso)` loads
only the named flavors. Dependency-side: pubid >= 2.0.90 (pubid#888)
and lutaml >= 0.12.39 (lutaml#1797, the implicit collection default excluded
from the Ractor metadata snapshot) are what make a pubid parse work inside a
Ractor — a `cast_value for nil` in a generated
setter means a model's Ractor metadata publish failed (an unshareable Proc
default), not a relaton bug. `spec/relaton/ractor_spec.rb`,
`spec/relaton/context_spec.rb`, `spec/relaton/prepare_spec.rb` and
`spec/relaton/tier1_shareable_spec.rb` guard all of this (audit: relaton#911).

**Run the suites with a UTF-8 locale.** With `LANG` unset Ruby reads files as
US-ASCII: `rake spec` then reports most suites as "no examples run" and aborts
in `SpecReporter.failure_details` with `Encoding::CompatibilityError`. Use
`LANG=C.UTF-8 bundle exec rake spec`.

## Testing

Each flavor's specs live in `spec/<flavor>/` and run **self-contained** against
the single gem: `rake spec` does `cd spec/<flavor> && rspec -I . .` per flavor.
Running each in its own dir keeps their CWD-relative fixture/cassette paths,
`__dir__`-relative index fixtures, `../../grammar` refs, and per-flavor
`before(:suite)` index hooks working without a fragile flat merge (no constant
or VCR-config collisions across flavors). Each `spec/<flavor>/` has its own
`.rspec` (`--require spec_helper`).

`rake spec` runs the flavor suites **in parallel** across a bounded pool of
worker threads (each thread spawns one `bundle exec rspec` subprocess — the
suites are already OS-process-isolated per flavor, so there is no shared
in-memory state to collide, and the per-flavor CWD keeps their
cassette/`testcache`/`.rspec_status`/`Dir.mktmpdir` paths distinct). Default
pool size is `min(Etc.nprocessors, suite_count)`; override with `JOBS=N`, and
`JOBS=1` restores a strictly sequential run. Each suite's output is **captured**
(not streamed), and a one-line `PASS`/`FAIL` + example-count + timing status
prints as each suite *completes* (out of order under the pool; the print is
mutex-guarded so lines never interleave). It ends with a compact report: an
aggregate `N passed, M failed (K suites, T total)` line (`T` is the summed
per-suite time), the full output of *only* the failing suites grouped at the
bottom, a verdict line naming them, and a real `wall:` clock line (well under
`T` thanks to the parallelism). Set `VERBOSE=1` to also dump each suite's full
captured output as one grouped block when it finishes. `FLAVOR_SPECS` is
auto-derived from `spec/*/` dirs that contain a `*_spec.rb` (so non-suite dirs
like `spec/vcr_cassettes/` are skipped). The pool runner (`SpecReporter.run_suites`,
worker-must-not-raise contract), the `JOBS` resolver (`SpecReporter.job_count`),
and the report/parsing logic are the pure `SpecReporter` module in
`tasks/spec_reporter.rb` (top-level `tasks/` — test-only tooling, **not** shipped;
the gemspec globs only `lib/`), unit-tested by `spec/tasks/`. Per-flavor
`rake spec:<flavor>` tasks still stream live output single-threaded (unchanged).

The **relaton-cli and relaton-render** suites ride the root bundle like every
other suite (`spec/cli`, `spec/render` — their code ships at `lib/relaton/cli`
and `lib/relaton/render`). `rake spec:all` runs the parallel flavor suite and
then `spec:cli` and `spec:render`; plain `rake spec` stays flavors-only.

- Umbrella (`Relaton::Db`) specs are in `spec/relaton/` directly (flattened — a
  cache-dir named `relaton` would otherwise collide with a `relaton/` subdir).
- **Umbrella specs test routing, not retrieval.** `spec/relaton/`'s job is that
  `Db#fetch` picks the right flavor processor and hands back that flavor's item,
  so they stub `Relaton::<Flavor>::Bibliography.get` and assert the returned
  class/docid. A flavor's own retrieval — index download, document fetch — is
  covered by `spec/<flavor>/`, which owns the fixtures for it. Don't drive an
  umbrella example through a real index/cassette: it duplicates flavor coverage
  and silently rots when the flavor moves. That is how `f7ae1d721` (BIPM
  `INDEXFILE` → `index-v2`) broke `db_spec.rb`'s "BIPM Meeting" example — its
  cassette still held the dead `index-v1.zip`, so VCR raised
  `UnhandledHTTPRequestError` even though nothing about routing had changed.
- **Cassettes never auto-rerecord — re-recording is a deliberate act.** Every
  VCR config — each `spec/<flavor>/support/vcr.rb`, the umbrella suite's
  `spec/relaton/support/umbrella.rb`, and the cli suite's
  `spec/cli/support/vcr.rb` — sets `re_record_interval: nil`, and
  `spec/relaton/vcr_policy_spec.rb` fails on any other value anywhere under
  `spec/` (so a copied config for a new flavor cannot bring the interval back). CI
  replays the committed cassettes hermetically, and a suite failure is a real
  regression or a real upstream move to reconcile — never ambient re-recording
  noise. (The former 7-day `re_record_interval` was removed fleet-wide in
  2026-10: the auto-rerecord fired inside CI against unreachable or drifted
  live hosts and wrote dead recordings. The umbrella and relaton-cli configs
  kept it until relaton#360: most umbrella cassettes read `relaton-data-*`
  records from GitHub, which are already stable Relaton, so a re-record had no
  publisher format change to detect — and it hid a stale OMG cassette, now a
  stub.) When upstream moves, re-record **deliberately** —
  delete the cassette and re-run that suite alone (never under parallel
  `rake spec`, which trips rate limits and writes 429/5xx bodies), then
  reconcile the fixtures in the same commit. **Don't `git checkout` a cassette
  diff you haven't diagnosed, and don't pin cassettes to `record: :none`** —
  the recorded interactions are the only executable record of each upstream
  contract. With no interval, `clean_outdated_http_interactions` does nothing
  either, and the one way to refresh is to delete the cassette: with no
  network the example then fails loudly instead of replaying.
- **A 404 on a data-repo document usually means a stale cached index fixture.**
  The common way a refresh turns a suite red: `relaton-data-<flavor>` renamed its
  documents and republished its index, but the suite's **cached** index —
  `spec/<flavor>/fixtures/index-v*.zip`, a curated subset, present in ~28 suites —
  still names the old files, so the document fetch 404s and `Bibliography.search`
  returns nil (surfacing as a `NoMethodError on nil` at the assertion). The fix is
  to **refresh the cached index fixture from the live published `index-v*.zip`**;
  do not revert the cassette and do not re-point the spec at some other document.
  Copy the live row **wholesale** — the `:id:` shape drifts along with the
  filename, and it can change the reference string a spec has to query. Observed
  in `spec/ieee/`, where the corrigendum row moved from
  `data/ieee-std-p802-16-2004-d-5-cor1-2005.yaml` to
  `data/ieee-p802-16-d5-cor-1-2005.yaml` *and* its base id went from
  `_type: pubid:ieee:standard` (with `year`, `prefix: P`) to
  `_type: pubid:ieee:project-draft-identifier` (with `type: P`, no year).
- **After a deliberate re-record, confirm the cassettes' `recorded_at` moved.**
  (Before relaton#360 a 7-day interval re-recorded silently, gated on a TCP
  ping to `example.com:80`; with the interval nil that path is gone.)
- **A cassette refresh is only half the reconciliation — the expected-XML fixtures
  go with it.** Many specs compare `to_xml` against a committed
  `spec/<flavor>/fixtures/*.xml`. Re-recording the cassette changes what the code
  produces, so that fixture must be regenerated in the same commit. Commit
  `5ae4c1b5` refreshed 16 ITU cassettes as *"Date and CDN-header churn only"*, but
  two carried real content — ITU delisted `G Suppl. 58`/`92` and published
  `93`/`94`, and the `relaton-data-itu` re-crawl gave `ITU-R BO.600-1` a
  `<uri type="pdf">` and the correct `1986-07-01` date. The fixtures stayed at
  their old content, and `main` went red. **Diagnostic:** if a cassette's diff is
  thousands of lines or its `content-length` moves, it is not header churn — check
  the fixture. To regenerate, delete the fixture and re-run the example, then
  justify every hunk against the cassette payload before keeping it.
- **`File.write file, xml unless File.exist? file` is a self-healing trap.** That
  idiom (e.g. `spec/itu/relaton/itu_spec.rb:127`, `:196`) is how a fixture is
  regenerated, but it also means a *deleted* fixture is silently recreated from
  whatever the current cassette says, and the example then always passes. It has
  stopped being an independent check. Never delete a fixture to "fix" a red spec —
  delete it only to regenerate deliberately, and read the resulting diff.
- **The one thing that is not upstream drift: a recorded transport failure.** A
  cassette that captured a 429/5xx (typically an empty body) recorded no data at
  all, so there is nothing to reconcile — re-record it cleanly. `rake spec` runs
  the suites **in parallel** by default, which is how this happens: Crossref caps
  at 10 req/s with 3 concurrent connections, and a parallel full run tripped it,
  writing `429 Too Many Requests` into 8 `spec/doi` cassettes. Re-record a
  rate-limited flavor by running **that suite alone** (`cd spec/doi && bundle exec
  rspec -I . .`), never under parallel `rake spec`. **For `spec/itu` one suite is
  still too much:** ITU's WAF throttles `/rec` specifically, and the BO crawler
  examples burst it at `delay: 0`, so a whole-suite re-record answers
  `/rec/R-REC-BO/en` with **HTTP 500** and writes two dead cassettes
  (`itu_r_rec_bo`, `itu_r_rec_bo_shallow`) — while `/pub` (`itu_r_rep_bo`) records
  fine alongside. Re-record those two **one example at a time**, with a pause
  between, and they come back 15 and 2 clean 200s. Note the 500: it is outside
  `Itu::Governor::THROTTLE_CODES` on purpose, so the crawler does not back off —
  it retries fast and fails. That is what reddened CI run `33460475573`, and it
  is upstream push-back, not an outage. Diagnostic shortcut:
  `git diff <cassette> | grep 'code:'` — a `200` → `4xx` flip is never a code
  regression. **Since `2a8fa827f` a `429` in a `spec/doi` cassette is not
  automatically a dead recording:** the client now treats a Crossref `429` as a
  throttle and retries, so the cassette holds `200 → 429 → 200` and the example
  still passes. Read the *whole* `grep 'code:'` output — an unanswered `429` is
  the broken one. A `spec/doi` cassette keeps such a recording **committed on
  purpose**: it is the throttle-retry path's coverage. Which ones is not fixed —
  the `429` lands wherever Crossref happens to throttle during a refresh, so it
  migrates. It sat in `book-section.yml` until the 2026-09-01 refresh moved it to
  `book-chapter.yml`, and since `5f444c72e` it is the **norm**, not the exception:
  the enrichment lookups (publisher-location, parent item, batched relation
  titles) are issued back-to-back with the record fetch, in the same second, and
  Crossref's anonymous limit answers the follow-up with a bare `429` (only
  Date/Content-Length/Connection) — the 2026-12-25 refresh left **11** cassettes
  holding an answered one. Locate them with
  `grep -l 'code: 429' spec/doi/vcr_cassettes/*.yml`
  rather than trusting a filename, and if a refresh ever leaves **no** cassette
  with an answered `429`, that path has lost its coverage.
- **A process-global client cache makes a cassette order-dependent.** A flavor
  whose HTTP client memoizes responses outside the example — `Relaton::W3c`
  reaches `api.w3.org` through `w3c_api`, whose `W3cApi::Hal` Singleton holds one
  `Lutaml::Hal::ModelRegister` cache for the whole process — records only what
  the cache was missing. `spec/w3c/vcr_cassettes/webrtc.yml` therefore never held
  the `GET /specifications/webrtc` its own examples make: an earlier example had
  already cached it. Such a cassette replays only in one example order, and the
  failure surfaces far from its cause — anything that reddens the earlier example
  leaves three later ones dying with `UnhandledHTTPRequestError`. The fix is a
  `before` hook that clears the cache (`spec/w3c/support/hal_cache.rb`), and a
  re-record made **with** that hook in place.
- **Known issue:** `spec/oiml/` marks 8 tests pending — `Pubid::Oiml::Identifier.from_hash`
  fails only inside the combined-gem bundle (a runtime-dep interaction; identical
  pubid/lutaml versions pass in isolation), so the OIML index can't deserialize.
  This is a real combined-gem bug surfaced by the full suite; needs a dependency
  bisect of the gemspec.

## Releasing

One gem ships from `.github/workflows/release.yml` (manual **Actions → release
→ Run workflow**, or a `do-release` `repository_dispatch`). Its `release` job
delegates to the shared `relaton/support` → `metanorma/ci` `rubygems-release.yml`:
for a non-`skip` `next_version` that job runs `gem bump --version <next> --tag
--push` on the one root `lib/relaton/version.rb`, then publishes `relaton` —
the CLI (`lib/relaton/cli`) and renderer ship inside it; there is no second gem.

**The `relaton-cli` rubygems artifact is a frozen compatibility shell.** The
shell releases ended at `3.1.0` (the last one published before the collapse):
it stays on rubygems.org — unpublishable by design — and keeps satisfying
legacy `relaton-cli ~> 3.0` resolvers through its `relaton >= 3.0.7, < 5`
dependency, which every current `relaton` release satisfies. `release.yml`
carries no `release-cli` job and no shell release ever happens again; a stray
"publishes relaton-cli in lockstep" claim is pre-collapse rot.

**Version numbers are the owner's call.** `next_version` is typed at dispatch;
do not infer one from semver theory (features may ride a patch line if that is
what the owner wants).

**The shared workflow ignores `release_command` on its OIDC path.** It runs
`release_command` only when the `rubygems-api-key` secret is non-empty. This
repo publishes through Trusted Publishing (OIDC), where the shared job runs
`gem build *.gemspec` in the root and pushes `relaton` only.

**The CLI frontend bundle.** `relaton index` ships a compiled Vue+Tailwind
bundle. Since the consolidation, its **dist is committed** at
`lib/relaton/cli/frontend/dist` — the release path needs no Node; refresh
`rake build:frontend` whenever `lib/relaton/cli/frontend/src` changes and
commit the result.

## Security scanning (CodeQL)

CodeQL runs here as GitHub **default setup** — there is no `codeql.yml` in
`.github/workflows/` and no in-repo config file, so scan scope and path filters
cannot be changed from a commit. Triage happens on the alert, not in the tree.
Three standing categories, so nobody re-derives them:

- **`rb/polynomial-redos` — dismiss `won't fix`, don't rewrite.** 19 are dismissed
  on that rule with a consistent rationale: these are flavor-parser regexes that
  run on parsed IDs and scraped fields, not attacker input. The rule is also
  **not reproducible against Onigmo**: its required-literal search prunes exactly
  the backtracking the rule models, so a pattern like `/\s*\(.*\z/m` or
  `/<[^>]+>/` measures flat-linear (≤5 ms) at 10k/20k/40k chars on every
  adversarial shape — a long whitespace run with no `(`, a `(` preceding one, a
  long `<` run with and without a `>`. **Measure before acting on a new one**; a
  rewrite that can't be backed by a failing test is churn. Broader ReDoS
  hardening is tracked separately against main.
- **`js/*` alerts are spec fixtures, not our code.** All of them
  (`js/xss-through-dom`, `js/xss`, `js/functionality-from-untrusted-*`,
  `js/overly-large-range`) sit in `spec/*/fixtures/*.html` and
  `spec/cli/assets/` — recorded upstream pages, replayed by VCR.
  Editing one to quiet a scanner would corrupt a fixture; see the cassette rules
  under **Testing**.
- **Workflow alerts on the `relaton-data-*` repos are not ours.** Those
  `deploy.yml`/`crawler.yml`/`check_data.yml` files are Cimas-generated from
  `relaton/support/cimas-config/gh-actions/`; a fix committed in a data repo is
  reverted by the next `cimas sync`. This repo's own `rake.yml` and `release.yml`
  already carry explicit `permissions:` blocks with a note saying so — **keep
  them**; removing one reopens `actions/missing-workflow-permissions`.

The one alert of this batch that was a real (if unexploited) defect is
`IndexItemNormalizer#strip_tags` in relaton-cli, and its history is the caution
worth keeping: stripping with `gsub(/<[^>]+>/, "")` let a match span a nested
`<`, so `<sc<x>ript>` lost the outer span and the fragments either side closed
back up into `ript>`. Narrowing to `/<[^<>]*>/` matches innermost-first and fixes
that, but then a single pass no longer suffices, and **re-running that gsub to a
fixed point is quadratic** — one nesting level peeled per pass over the whole
string, measured at 0.7 s for 8k chars. That trade — a real ReDoS accepted to
close a theoretical one — is the trap. It is now a single left-to-right
bracket-counting pass: linear, no backtracking, and byte-identical to the old
regex on well-formed input (verified over 200k generated values). Don't put the
regex back.

## Conventions to keep

- **One guidance doc.** This root `CLAUDE.md` is the repository's only
  auto-loaded guidance. Per-component architecture notes live in
  `docs/<name>.md` (one per flavor, plus `db`, `index`, `core`, `sdo`,
  `bib`, `logger`) — referenced, never auto-loaded, excluded from the
  packaged gem. The nested `lib/**/CLAUDE.md` files are gone: they were
  monorepo relics (each documented a separate gem with its own pins),
  they fragmented guidance into 42 independently-drifting scopes, and
  their drift misled (the ietf one still named equivalent-xml's matcher
  after the canon migration). Keep invariants here; keep architecture
  walkthroughs in `docs/`.
- **Adding a flavor:** drop `lib/relaton/<flavor>/…` (with a `processor.rb`; the
  flavor's `grammar_hash` should hash `Relaton::VERSION` — don't add a per-flavor
  `version.rb`), add an `autoload` line to
  `lib/relaton.rb`, make its `Bibliography.get` accept its own pubid as well as
  a String, without mutating it (`Relaton::Db` hands `get` the parse it routed
  and keyed the cache with — see "One parse per fetch" in
  `docs/db.md`), add the prefix to `Relaton::Db::Registry::SUPPORTED_GEMS`,
  add its external deps to `relaton.gemspec`, add its model to
  `relaton-models` and run `rake grammar:sync` (or validate against
  `biblio-compile.rng` if its `ext` adds nothing), add specs under
  `spec/<flavor>/`, and a `docs/<flavor>.md`
  architecture note.
  For the `Db` cache key, the processor sets `@pubid_flavor` (or
  `@pubid_identifier`, which leaves `#prefixes` alone); it overrides
  `cache_pubid` only when `get` reads an unparseable reference as a miss.
  If the flavor's printed docid omits an edition the item keeps elsewhere
  (IHO, ECMA), it overrides `item_cache_key` to add it, or the `Db` cache
  stores all editions in one file (relaton#408; `docs/db.md`).
- **Index-file constant.** A flavor that publishes an index names it with a single
  `INDEXFILE = "index-vN"` constant (one word, **no extension**) in its top-level
  `lib/relaton/<flavor>.rb`; call sites append `.yaml`/`.zip` (`"#{INDEXFILE}.yaml"`,
  `"#{INDEXFILE}.zip"`). Don't embed the extension in the constant or hardcode
  `index-vN.zip` at a call site. The BIPM flavor
  advanced its single `INDEXFILE` to the pubid `index-v2` (`_type: pubid:bipm:*`,
  built/read via `pubid_class: ::Pubid::Bipm::Identifier`); the legacy bespoke
  `index-v1` is no longer produced here — `relaton-data-bipm`'s crawler still
  emits it using the retained public `Relaton::Bipm::Id`. See
  `docs/bipm.md`. **IANA** followed the same shape: its `INDEXFILE`
  is now the pubid `index-v2` (`_type: pubid:iana:registry`, via
  `pubid_class: ::Pubid::Iana::Identifier`), and `relaton-data-iana`'s crawler
  derives the legacy `index-v1` from it. IANA ids carry no document number, so
  the bsearch key `number` holds the **top-level registry slug** — it was empty
  before pubid `feat/iana-index-number`, which would have bucketed all 3405 rows
  together and silently degraded the search. See `docs/iana.md`.
  **W3C** is the same shape again, and is the pilot for the 4 flavors that still
  parse ids by hand: its `INDEXFILE` is the pubid `index-v2`
  (`_type: pubid:w3c:*`, via `pubid_class: ::Pubid::W3c::Identifier`), the
  bespoke `index-v1` moves to `relaton-data-w3c`'s crawler (which keeps using the
  retained public `Relaton::W3c::PubId`), and the slug reaches the bsearch key
  through `Relaton::W3c::Docidentifier#pubid` — W3C ids are named rather than
  numbered, so pubid #339 had to rename the slug attribute `code` -> `number`
  (no alias) before an index-v2 was possible at all. The consumer narrows with
  the subset match `pubid === row[:id]` (see **Matching a reference**); a URL
  and a leading `TR-` are normalized in the flavor, since neither is an
  identifier. See `docs/w3c.md`.
  **3GPP** is the same shape at the largest scale in the gem — 88,464 rows,
  3,767 number buckets, largest 979 — so it is where the "`pubid_class:` alone
  fixes nothing" rule bites hardest: `Type#search_candidates` narrows only for a
  non-`String` query, so the producer and the consumer both pass
  `pubid_class: ::Pubid::Tgpp::Identifier` **and** `Bibliography` passes a
  parsed pubid. (`remove_index_file` is not a `pubid_class:` site — the delete
  never reads the index; see `docs/index.md`.) The 3GPP-specific
  trap: `Pubid::Tgpp#to_s` omits the `3GPP `
  publisher token by default (it renders the index id), so `Docidentifier`
  re-renders with `with_publisher: true` or every mutation strips the prefix.
  The migration also needed two pubid fixes, both merged — a bare
  `3GPP TS 23.207` must parse, and `parts` must default to `[]` on
  deserialization as well as on parse, or `matches?` rejects every part-less
  row. Selection is by highest **version**, segments compared as
  integers — a deliberate change from an arbitrary string `min_by`, measured at
  86% vs 2% against publication dates. See `docs/3gpp.md`.
  **ECMA** is the same shape: its `INDEXFILE` is the pubid `index-v2`
  (`_type: pubid:ecma:*`, via `pubid_class: ::Pubid::Ecma::Identifier`), and
  `relaton-data-ecma`'s crawler derives the legacy `index-v1` from it. What
  forced pubid work first is that `add_or_update` keys on a bare `to_s` and the
  ECMA renderer printed no edition: 740 of the 804 published rows carry one, so
  the keys collapsed 804 → 421 and a crawl dropped 383 rows while reporting
  success. pubid now renders ` ed<N>`/` vol<N>` **by default**, and
  `Relaton::Ecma::Docidentifier` opts out with
  `to_s(with_edition: false, with_volume: false)` — the document's own printed
  id is bare, the index key is not. That split is why this flavor needed a
  `Docidentifier` at all. Selection is by highest **edition**, segments compared
  as integers, then lowest volume; a string compare made `"9"` beat `"17"` and
  returned the older document in 5 of 421 families. See
  `docs/ecma.md`.
  **CalConnect** is the same shape and the cheapest instance of it: its
  `INDEXFILE` is the pubid `index-v2` (`_type: pubid:calconnect:standard`, via
  `pubid_class: ::Pubid::Calconnect::Identifier`), and this gem no longer
  produces the legacy `index-v1` (how `relaton-data-calconnect` rebuilds it is
  the one way this flavor departs from the others — see the end of this
  paragraph). **No pubid change was needed** —
  `Pubid::Calconnect` already parses all 191 published ids, round-trips `to_s`
  to the published string exactly, and renders 191 distinct keys. It also needs
  no render flags at all: pubid prints the publisher by default and the flavor
  models no edition or volume, so the index key and the document's own printed
  id are one string — the opposite of both ECMA (opts two out) and 3GPP (opts
  one in). Its number is a plain `String` to keep leading zeros (`0001`) and
  sub-numbers (`0812-1`, `0707.1`) in one token; CalConnect models no part, so
  `Docidentifier#remove_part!` is a no-op **by design**. The consumer narrows
  with `matches?`, ignoring only the date; the series is never ignorable, and
  neither is its absence (`CC 36010` must not match `CC/WD 36010`). That ended
  a silently ambiguous substring scan in which `CC/DIR 1000` answered with five
  documents. Ordering is newest-date-first and had to be made explicit: rows
  sharing a number arrive unordered, so a bare `CC/S 0601` used to return an
  arbitrary one of its two years. `relaton-data-calconnect` is the one data repo
  that does **not** derive `index-v1` from the v2 rows — it rebuilds it from
  each document's own primary docidentifier, so its v1 never depends on pubid
  and this gem carries no v1 fixture and no v1 assertion. See
  `docs/calconnect.md`.
  **OASIS** is the same shape, and is the worked example of splitting the
  migration **producer-first** when the data repo has not republished yet: the
  gem started writing the pubid `index-v2` (`_type: pubid:oasis:standard`, via
  `pubid_class: ::Pubid::Oasis::Identifier`) while a clearly-marked temporary
  `INDEXFILE_V1` carried the read side, and the consumer followed once
  `relaton-data-oasis` published v2 and began deriving v1 from those rows.
  Never dual-write v1 here. OASIS ids are free-form slugs that pubid keeps
  verbatim in `original`, so `Docidentifier` leaves the three mutators as the
  inherited no-ops — a component mutation is invisible in the printed id — and
  the flavor supplies the `OASIS ` publisher token in `parse_ref` rather than
  in the grammar, since a bare slug is a reference a caller writes, not an
  identifier. It needed the same key fix IANA and W3C did: merged pubid
  `cfe8ee84` renames `spec` -> `number` (the specification name, so a spec's
  versions cluster); without it all 605 rows key on `""`. Selection is by
  **exact printed id** first, then newest version, then the least qualified
  row — five records are a bare spec name with versioned siblings (`EDXL`,
  `OData`, `OSLC`, `SAML`, `WSS`), and without the exact rule three of them
  answered with a sibling. All 605 published ids resolve to their own record.
  See `docs/oasis.md`.
  **JIS** was the last flavor that wrote both generations. Its `INDEXFILE` is
  now the pubid `index-v2` (via `pubid_class: ::Pubid::Jis::Identifier`), and
  `relaton-data-jis`'s crawler rebuilds `index-v1` from `data/`, as XSF does.
  That rebuild is exact: on the 2026-09-10 data, all 21,496 v1 row ids are the
  primary `docidentifier` of their document, and the released consumer sorts
  its search result by id, so the row order does not matter. **Merge order:**
  the data repo's rebuild must land first. That crawler resolves `relaton` from
  `main` on every run, so a gem that stopped writing v1 before the rebuild
  existed would delete `index-v1` from the published branch.
  The index schema
  and data-repo publishing/Pages contract are specified in
  `docs/data-repository-format.adoc`; see also `docs/index.md`.
- **A flavor with no index migrates to pubid in the BSI shape.** `INDEXFILE` and
  `pubid_class:` are the *index* half of a pubid migration, and a flavor that
  scrapes has neither. **CEN** is the worked example: it crawls
  `standards.cencenelec.eu`, publishes no index and has no data repo, so the
  migration is parse the query with pubid, select the hits with
  `query === hit.pubid`, and back the `Docidentifier` with pubid —
  no index, no `pubid_class:`, no data-repo step. Two rules generalize from it.
  First, **`#root` is the accessor that answers for every form**: an
  `AdoptedEuropeanNorm` (`CEN ISO/TS 21003-7:2019`) holds its number, part and
  year on the adopted ISO identifier, so `base_document.year` is nil where
  `root.year` is `"2019"` — over the 67-reference probe corpus `root.year`
  matched the old regex on every parseable reference and `base_document.year`
  missed all three adopted forms. Second, **decide "the query omitted this"
  by exclusion, not by an accessor**: `id.exclude(*keys) == id` is true exactly
  when the component is absent, and it keeps working for the components that
  live on a nested identifier, where the direct accessor reads nil. `===` makes
  the same decision for the selection, so CEN needs the idiom only where it
  appends the `year` argument. A base reference must never match its own
  amendment's record; `===` requires the same class, which enforces that.
  See `docs/cen.md`. **GB** is the same shape over three portal
  scrapers, and it is the counter-example to CEN's `===`: it selects its hits
  with `matches?`, because pubid does not make a GB `part` strict (next
  bullet). See `docs/gb.md`.
- **Matching a reference: `reference === row`, where a nil is a wildcard.**
  pubid's `Pubid::SubsetMatch` gives every identifier an **asymmetric** `===`:
  the reference is the receiver, and a component it leaves nil or empty matches
  any value, while identical classes are required. That replaces computing an
  `ignore:` list per flavor, because `===` reads the omission from the reference
  itself. It is also **`Index::Type#search`'s default** when the call passes no
  block, so OASIS, W3C, XSF, IALA, OGC, ECMA, 3GPP, CalConnect and GOST
  just call `index.search(pubid)`; ETSI passes a block that strips
  the row's parts for a part-less reference (see `docs/etsi.md`
  — `#to_all_parts` would drop the version and the date too), and Plateau
  one that strips the row's Handbook volume for an edition-less reference,
  because pubid makes `volume` strict (see `docs/plateau.md`). A caller that needs exact
  equality passes `exact: true` (`==`) and says why:
  `Relaton::Ccsds::HitCollection#rows`, `Relaton::Ietf::Scraper#fetch_doc`,
  a dated GOST or an edition-bearing Plateau reference, and an OIML Bulletin (see
  `docs/index.md`). JCGM and CEN (`search_filter`, over portal
  hits) call `===` directly. CCSDS's
  crawler (`Data::Fetcher#search_relations`/`#search_translations`) did too, until
  pubid#408 made CCSDS `language` `subset_strict`. It now matches with
  `row[:id].exclude(:language) == bibid_pid`, because discovering translations is
  a wildcard query. A flavor can have both kinds of consumer: `===` serves a user
  reference, and a crawler that discovers related records must name its wildcard.
  Two flavor properties decide whether a site may switch:
  - **A nil must mean "any value", not "this document has none".** ECMA `part`,
    3GPP `suffix`/`parts`, ETSI `parts`, CalConnect `series`, CEN stage, GOST `copublisher`,
    Plateau `annex`, OIML `suffix`/`part` and CCSDS `language`/`suffix` (in
    `HitCollection#rows`) read a nil as "none", so `===` would widen the match —
    `ECMA-418` would answer with `ECMA-418-1`. pubid#408 added the per-attribute
    hook `subset_strict`, and declared it for these nine flavors. Seven
    switched to `===`: ECMA, 3GPP, ETSI, CalConnect, CEN, GOST and Plateau.
    It missed GB `part`, which reads a nil the same way — measured on pubid
    `622f9e99`, `GB/T 20223-2006 === GB/T 20223.1-2006` is true, and that is
    the pair `spec/gb/relaton/gb_spec.rb` forbids — so GB keeps `matches?` in
    `Bibliography.search_filter` (it has no index). It missed CCSDS
    `suffix`: `CCSDS 101.0-B-4 === CCSDS 101.0-B-4-S` is still true, so
    `HitCollection#rows` keeps `exact: true`. It also missed OIML `language`
    and `subpart`, and OIML compares the `year_on_base` render flag, so OIML
    keeps its own `pubid_match?` (see `docs/oiml.md`).
    **Before a site switches to `===`, measure `===` against the old match**
    over the flavor's index — the full data index where one is at hand, since
    a fixture subset can miss a whole class (the 11-row OIML fixture showed 0
    differences; the 5,646-row data index showed 192 regressions). Build
    queries from every row and from its forms without each optional component,
    parse them from text as a caller does (an `exclude` copy can differ from a
    parsed reference), and compare over each `root.number` bucket. ECMA,
    3GPP (the full 88,464-row data index), CalConnect, GOST (the full
    37,508-row data index), Plateau and CEN agreed on every pair. ETSI did not, and there the old match was the defect: it
    let a base reference reach its own amendment or corrigendum
    (`ETSI ETR 310` → `ETR 310/C1`). A switch that changes an answer needs a
    spec that pins the new one.
  - **The site must not ignore a value the query states.** ISO (edition,
    `all_parts`, default stage), IEC, ITU, BSI and JIS (the year — they need
    every year for the "found other years" message) and BIPM (the default
    `form`) ignore stated values on purpose, so `===` would narrow the match.
    They keep `exclude`/`matches?`.
  `#exclude` stays what it is: a way to build a copy without a component, for
  rendering and for the mutators (`Docidentifier#remove_date!`, …).
- **A query reference the flavor's grammar cannot read falls back to the
  flavor as written (relaton#235).** A flavor's `cache_pubid` parse of the
  caller's reference rescues `ArgumentError`, `Pubid::Errors::Error` and
  `Parslet::ParseFailed` to nil, with a log line: `get` then receives the
  String and normalizes it itself — a prefixed spelling the flavor still
  reads (`IETF RFC 7200`) fetches, and one nothing reads (`NIST 123`)
  answers not-found instead of crashing the caller's compile. The raise the
  fallback replaced used to reach relaton-cli's `"…" is not a recognized
  standards identifier` message; the log line keeps that signal. Rescue a
  parse on the data side as before —
  a catalogue hit (`Relaton::Bsi::Hit#pubid`), a machine-derived probe
  (`Relaton::Bipm::Bibliography.year_number_retry`, ISO's type/stage probe),
  a crawl — and never on a helper that parses both the query and the data:
  BSI's shared `Bibliography.parse` is how one flavor survived the sweep.
  Do not wrap `get` in a `rescue StandardError` that relabels errors: it
  catches the parse error too, and it turns a transport failure into a class
  that `Relaton::Db#net_retry` does not retry (only `Relaton::RequestError` is
  retried). Rescue the transport errors by name, as JCGM and Plateau do.
  Intentional exception: IETF (an out-of-flavor ref logs "Not found"). ITU
  was the other one — its local Parslet grammar silently dropped what it could
  not read (`ITU-T H.222.0 v10 (04/2025)` became `ITU-T H.222.0`) — until it
  moved to `Pubid::Itu` for the query too; a hit code ITU's live API spells
  unparseably is data, and `Bibliography.search_filter` drops that hit.
- **ANSI is a prefix-owning flavor over curated records (relaton#45).** ANSI
  publishes no machine-readable catalogue, so `Relaton::Ansi` owns the `ANSI`
  prefix and holds no index; a small curated set of records lives in
  `data/ansi/` (currently `ANSI X9.62-2005`, from the archived official ANSI
  Webstore page). Any other designation answers nil and falls through to the
  co-publishers' flavors (`Processor#copublishers` names the parse's
  co-publishers — and IEEE for a *bare* designation, whose series
  (`C37`, `C63`, `N135`, …) live in IEEE's catalogue as `ANSI`/`ANSI/IEEE`
  rows). Two rules keep the fallthrough intact. **Register it after IEEE in
  `SUPPORTED_GEMS`**: parse-first routing sends every parseable `ANSI …`
  reference to ANSI regardless of order, but a reference no grammar parses
  goes to the first flavor whose prefix/defaultprefix matches — IEEE claims
  bare `ANSI <text>` and answers through its substring scan
  (`parse_pubid` → raw String), and ANSI-first would turn those answers into
  misses. **Don't give ANSI records or a data repo** until a source exists
  (the plan is per accredited developer — NISO via Crossref, X9 — or a
  webstore API/allowlist; see `docs/ansi.md`). An ANSI record is a plain
  `Bib::ItemData`.
- **NISO is its own flavor (relaton#45).** `Relaton::Niso` owns the `NISO`
  prefix and the Crossref prefix `10.3789` dataset (NISO RP/TR and joint
  ANSI/NISO Z39 designations), in `relaton-data-niso`. `ANSI/NISO …` still
  parses as `Pubid::Ansi` and routes to ANSI; it answers through ANSI's
  co-publisher fall-through into `Relaton::Niso::Processor#cache_pubid`,
  which reads the ANSI-led form as `Pubid::Ansi`. The NISO data index uses
  `pubid_class: ::Pubid::Identifier` (not `Pubid::Niso`) because its rows
  mix `Pubid::Niso` RP/TR ids and `Pubid::Ansi` joint ids; do not narrow it
  back to one flavor class.
- **NEMA is its own flavor (relaton#838).** `Relaton::Nema` owns the `NEMA`
  prefix and the NEMA Standards Store dataset (`nema-store`, crawled into
  `relaton-data-nema`). Bare `NEMA …` designations route to NEMA by their
  exact `Pubid::Nema` parse; the store's space form `ANSI NEMA …` is not an
  exact parse (pubid renders it `ANSI/NEMA …`) and is claimed by NEMA's
  `defaultprefix`, so `relaton/nema` is registered before `relaton/ieee`
  (IEEE's `defaultprefix` claims `ANSI <text>`) and its regex also claims
  the co-published `ANSI/ASHRAE/NEMA …` form. `ANSI/NEMA …` still parses as
  `Pubid::Nema` and routes to ANSI as its printed lead; ANSI's co-publisher
  fall-through asks NEMA. NEMA claims no bare `ANSI …` reference. The store
  prints designations the grammar cannot read (`NTCIP …`, multi-mark
  affirmations, free text): those records are written to `data/` but left
  out of the index and reported as crawl errors. The flavor needs pubid's
  `Pubid::Nema` (pubid#863/#867), pinned by the Gemfile ref; the gemspec
  floor is unchanged pending the owner's call.
- Don't reintroduce per-flavor gems/gemspecs or the combined-build step — it's
  one gem now.
- Don't add `relaton-cli` as a runtime dep of `relaton`.
- Keep `VERSION` single-sourced in `lib/relaton/version.rb`.
- Scratch/one-off scripts go under `/tmp/`, not the project root.
```
