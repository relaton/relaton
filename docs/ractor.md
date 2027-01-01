# Ractors — architecture notes

The gem is Ractor-safe since 3.1.60: `require "relaton"`, a `Relaton::Db`,
flavor registration, pubid parsing and bib item (de)serialization all work in
non-main Ractors (`spec/relaton/ractor_spec.rb` is the executable record).
Safety rests on one architecture: every piece of the gem's state is classified
into one of two tiers, and nothing mutable ever crosses a Ractor boundary
implicitly.

## Tier 1 — global read-only (shared)

Load-time immutable data is deep-frozen and made shareable; every Ractor reads
the same objects:

- `Relaton::SCHEMA_VERSIONS` (`bib/versions.json`, `Ractor.make_shareable`).
- The stdlib `Logger::Severity::LEVELS` table, deep-frozen at load
  (`logger.rb`) so `Logger::Severity.coerce` works anywhere.
- `Db::Registry::SUPPORTED_GEMS`, the frozen flavor list.
- The renderer's i18n tables (`Render::Iso690::I18n::LANG_ALIASES`), its
  identifier-kind prefix table (`Render::Iso690::IdentifierKinds::PREFIXES`)
  and its style tables.
- Every flavor's `PAGES_URL` / `INDEXFILE`, every `Doctype::TYPES`, the Db
  cache's `EDITION_COMPONENTS` / `LANGUAGE_COMPONENTS`, `Context::SEALABLE`,
  the Precono profile (`Profile::FRAGMENT` / `Profile::CHANNELS`), and the
  crawlers' lookup tables.

Add tier-1 state as a constant assigned **at load time only** (constants
reassigned after a Ractor was created are read under different visibility
rules) and deep-freeze it with the gem's one helper:

```ruby
require_relative "../shareable"        # lib/relaton/shareable.rb
# Qualify the helper: a file that declares `module Relaton::Bsi` (compact
# form) has no lexical `Relaton` scope, so a bare `Shareable` would not resolve.
PAGES_URL = Relaton::Shareable.deep_freeze("https://relaton.github.io/relaton-data-iso/")
TYPES     = Relaton::Shareable.deep_freeze(%w[guide standard amendment])
SHORTTYPE = Relaton::Shareable.deep_freeze("Resolution" => "RES")
```

`Shareable.deep_freeze` freezes the value and every String/Array/Hash it
reaches, in place, at load. `.freeze` alone is not enough: `[1].freeze` and
`%w[a b].freeze` in a file without `# frozen_string_literal: true` are **not**
shareable, because their elements are still mutable — and a non-main Ractor
reading such a constant raises
`Ractor::IsolationError: can not access non-shareable objects in constant …`.
The helper refuses an object with identity (`URI`, a client) on purpose: that
is Context, not tier 1. Its own comment names the rule; the audit that found
the 131 unshareable constants is relaton#911.

**A table of Procs is never tier 1** — a Proc's `self` is not shareable, so
`Ractor.make_shareable` refuses it. Two such tables are load-time model
declarations (`Bib::ItemShared::ATTRIBUTES` / `XML_BODY`): they are read only
while the **main Ractor** loads a model, which is what {prepare!} guarantees
(next section) and the reason it exists. Any other Proc table is Context: see
`Org::Query.filters` (per-Ractor, `Org::Query.reset_filters!`).

`spec/relaton/tier1_shareable_spec.rb` sweeps every constant under `Relaton`
after loading `lib/relaton/**` and fails on anything unshareable that is not
in its two-entry allowlist; `spec/relaton/ractor_spec.rb` reads the fetch-path
constants from a worker.

## Before you spawn a worker: `Relaton.prepare!`

**A non-main Ractor must never load gem code.** Ruby does not refuse the
`require` — the file runs, and its constants land in the process-wide table —
but every object the file created belongs to the worker that required it, so
the worker raises on the first unshareable constant it reads back
(`Ractor::IsolationError: can not access non-shareable objects in constant …`),
the constants stay readable only in the main Ractor, and the flavor's lazy load
is spent for the whole process. A worker that loads flavor code does not fail
loudly; it poisons the process.

Flavor code is loaded lazily (each processor requires its flavor inside
`get`/`from_xml`/`from_yaml`/`grammar_hash`/`remove_index_file`; several
flavors load their model through `autoload`; `pubid` is required on the first
parse). Main-Ractor *loading* does not propagate to workers, exactly as
main-Ractor configuration does not. The explicit channel is:

```ruby
Relaton.prepare!                        # every registered flavor
Relaton.prepare!(:iso, :iec)            # only the flavors this process will use
snapshot = Relaton::Context.seal        # configuration — the other half
Ractor.new(snapshot) do |sealed|
  Relaton::Context.adopt(sealed)
  Relaton::Db.new(nil, nil).fetch("ISO 9001", nil, {})
end
```

`Relaton.prepare!` runs in the main Ractor and loads, per flavor, what that
flavor's runtime path needs — its own declaration
`Core::Processor#runtime_requires` (default: the flavor's top-level file;
`Gb` adds its three scrapers, `Itu` its `data_parser_t`) — then forces every
pending `autoload` and every lazy flavor namespace in scope and the gem's shared fetch
components (`SHARED_COMPONENTS`: Bib, Index, Core, Db, Logger, Equivalence,
Json, Store, Profile, Diagnostics, Log), and requires `pubid`. Flavors the
caller did not name are left untouched, so `prepare!(:iso)` does not load the
other forty-two — and so are
the optional components a named call does not touch (`Sdo`, `Org`, `Cloud`,
`VProfile`, `Bibdata`): a worker that uses one needs the no-argument
`prepare!`, or the component loaded in the main Ractor beforehand. It is
idempotent and returns the processors it prepared.
`spec/relaton/prepare_spec.rb` guards it.

It also publishes the lutaml-model state (`Relaton.publish_model_state`, the
last step): every loaded model class has its compiled seed methods and XML
rule records built in the main Ractor via lutaml-model's own
`publish_ractor_state!`. Ruby 4.1 refuses the class modification a worker
would otherwise do on first transform ("can not modify … because it is created
by another Ractor", relaton#940), so a model first parsed in a worker raised.
The two delegated classes lutaml-model does not publish (it adds their
`lutaml_register` / `lutaml_parent` / `lutaml_root` accessors lazily, with a
class_eval) declare those accessors themselves at load:
`Relaton::Bib::ItemData` (inherited by every flavor's `ItemData`) and
`Relaton::Bibcollection`.

A consumer whose own seal force-loads `::Relaton` instead of calling
`Relaton.prepare!` does not get the model-state publication: call
`Relaton.prepare!` (or `Relaton.publish_model_state`) in the main Ractor
before spawning workers.

## Tier 2 — Context (per Ractor, never implicitly shared)

Everything mutable or with identity is owned by `Relaton::Context`
(`lib/relaton/context.rb`): the Db/Logger/Index/Sdo configuration, the flavor
registry, the index pool, the equivalence tables, the index file locks, the
lazy singletons (`Sdo::Store`, `Cli::RelatonDb`, `Nist::PubsExport`,
`Ccsds::IsoReferences`, `Doi::Http.agent`, `Doi::Crossref.agent`,
`Un::TokenGenerator`'s token and parsed WASM module, `W3c::SafeRealize`'s
crawl state, `Bsi::Scraper`'s GraphQL surface), the loaded tables
(`Nist::Cswp`, `Org::Schemes`), `Evs::Scraper`'s publisher,
`Itu::NullCache`, `Cli::FrontendAssets.dist_dir`, the renderer's
warn-once memo, the org query's filter predicates and the bounded pubid parse
memo (`Core::Processor.cached_pubid`).

- **One Context per Ractor.** `Context.current` reads the Ractor's own store
  (`Ractor.current[KEY]`), shared by that Ractor's threads and invisible to
  every other Ractor. On engines without Ractor the process has a single
  context. The loading Ractor seeds its context eagerly; a worker seeds on its
  first `.current` — call it once at the top of a Ractor block before spawning
  threads inside it.
- **A slot memoizes.** Owners use `Context.current.fetch(:slot) { build }`;
  `reset(:slot)` drops it, and the owners expose the public reset seams the
  specs use instead of `instance_variable_set`
  (`Db.reset_configuration!`, `Logger.reset_configuration!`,
  `Index.reset_configuration!` / `reset_pool!`, `Sdo.reset_configuration!`,
  `Equivalence.reset!`, `Nist::PubsExport.reset!`, `Nist::Cswp.reset!`,
  `Org::Schemes.reset!`, `Org::Query.reset_filters!`,
  `Doi::Http.reset_agent!`, `Doi::Crossref.reset_agent!`,
  `Itu::NullCache.reset!`, `Render::Iso690::I18n.reset!`,
  `Evs::Scraper.reset!`, `Un::TokenGenerator.reset!`, `Bsi::Scraper.reset!`,
  `W3c::SafeRealize.reset!`).
- **Worker cost.** A worker Ractor builds its own registry but does not
  re-require the processor files: it reads the classes the main Ractor
  already loaded (`~1 ms` for the 43 flavors; a `require` under a Ractor
  costs ~0.7 ms per path). Indexes are still reloaded per Ractor: context is
  per-Ractor by design, so each Ractor pays for what it uses.
- **A worker never loads flavor code** — call `Relaton.prepare!` in the main
  Ractor first (see above). The registry's fallback `require` (the branch it
  takes when the flavor module has no `Processor` yet) is a main-Ractor path
  only; reaching it from a worker is the defect `prepare!` exists to prevent.
- **Runtime registrations are per-Ractor too.** `Registry#register` in the
  main Ractor is invisible to workers (each registry is that Ractor's
  context). A processor class is shareable: pass it to the worker and
  register it there, or add the flavor to `SUPPORTED_GEMS` —
  `Ractor.new(MyProcessor) { |klass| Relaton::Db::Registry.instance.register(klass) }`.

## The explicit cross-Ractor channel: seal / adopt

Context may cross a boundary, but only when the code that spawns the worker
says so, and only in the safe direction:

```ruby
snapshot = Relaton::Context.seal          # deep-frozen shareable Hash
worker = Ractor.new(snapshot) do |sealed|
  Relaton::Context.adopt(sealed)          # mutable copies, this Ractor's own
  ...
end
```

- `.seal` publishes only the `SEALABLE` slots — `db_configuration`,
  `index_config`, `sdo_configuration` — and for each a **value**: the config
  class to rebuild and its listed plain-value attributes (strings, numbers,
  booleans, classes). The live configuration objects never cross and are
  never frozen (`Ractor.make_shareable` freezes what it reaches, in place);
  a listed attribute holding any other object raises `Context::Unsealable`.
  The logger pool (an IO holder), the registries, pools, locks and memos are
  not in the table and are never sealed.
- `.adopt` rebuilds each configuration as the worker's own: the class is
  instantiated fresh and the sealed values are installed as mutable copies.
  The worker reads the sealing Ractor's configuration and may change its own
  afterwards; the snapshot stays frozen and untouched.
- A slot no configuration entry point has touched is not in the snapshot, so
  an adopted worker rebuilds it from the environment like any Ractor would.

## Laws

1. Never store lazy gem state in a class/module instance variable or a
   class variable — it raises `Ractor::IsolationError` from a non-main
   Ractor. Use `Relaton::Context.current.fetch(:slot) { build }`.
2. Never hand a mutable object to `Ractor.new` or a port; pass `Context.seal`
   snapshots and shareable data.
3. Main-Ractor configuration does not propagate to workers implicitly —
   seal/adopt explicitly, or the worker gets environment defaults.
4. A pubid object, a bib item, a processor or a Db belongs to one Ractor;
   hand values (strings, hashes, shareable snapshots) across instead.
5. Per-Ractor file locks mean two Ractors pointed at the same `~/.relaton`
   directory do **not** exclude each other by mutex alone: `Index::FileIO`
   takes an advisory `File.flock` on a sibling `<index file>.lock` around
   the per-file critical section (relaton#877), which serializes Ractors
   and processes sharing a cache dir. A read-only cache dir cannot hold a
   lock file and runs unlocked. Other cache writers must do the same.
6. A non-main Ractor never loads gem code — no `require` from a worker, and
   no `autoload` left pending either: call `Relaton.prepare!` in the main
   Ractor before spawning. Main-Ractor loading does not propagate, exactly as
   main-Ractor configuration does not.
7. A load-time constant is tier 1 only when it is shareable: declare it with
   `Shareable.deep_freeze` (or `.freeze` on a String literal). A table of
   Procs is never tier 1 — it is a Context slot (built per Ractor, with an
   owner `reset_…!` seam) unless it is a `Bib::ItemShared` model-declaration
   body, read in the main Ractor only.

## Dependency-side limits

- pubid >= 2.0.90 (pubid#888) and lutaml >= 0.12.39 (lutaml#1797) are what make
  a pubid parse and a model (de)serialization work inside a Ractor — a
  `cast_value for nil` in a generated setter means a model's Ractor metadata
  publish failed (an unshareable Proc default), not a relaton bug.
- **A GraphQL client is main-Ractor work.** `Bsi::Scraper.surface` is a
  Context slot, but the graphql gem's schema loading writes class ivars
  (`GraphQL::Schema::Member::TypeSystemHelpers#inherited`), which no non-main
  Ractor may do. A worker reads the tier-1 constants (`ENDPOINT`,
  `SCHEMA_PATH`, `DOCUMENT`); a BSI scrape runs in the main Ractor.

## Supported Rubies

Ractor paths are gated on `defined?(::Ractor)`: on engines without Ractor
(JRuby, TruffleRuby) the process has a single context and the gem behaves as
it did before per-Ractor state existed. CI runs the Ractor suite on the
supported MRI lines; the Windows Ractor scheduler is gated off
(`spec/relaton/ractor_spec.rb`).
