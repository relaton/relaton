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
- The renderer's i18n tables (`Render::Iso690::I18n::LANG_ALIASES`).

Add tier-1 state as a constant assigned **at load time only** (constants
reassigned after a Ractor was created are read under different visibility
rules). `spec/relaton/ractor_spec.rb` asserts shareability for the load-time
tables.

## Tier 2 — Context (per Ractor, never implicitly shared)

Everything mutable or with identity is owned by `Relaton::Context`
(`lib/relaton/context.rb`): the Db/Logger/Index/Sdo configuration, the flavor
registry, the index pool, the equivalence tables, the index file locks, the
lazy singletons (`Sdo::Store`, `Cli::RelatonDb`, `Nist::PubsExport`,
`Ccsds::IsoReferences`) and the bounded pubid parse memo
(`Core::Processor.cached_pubid`).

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
  `Equivalence.reset!`, `Nist::PubsExport.reset!`).
- **Worker cost.** A worker Ractor builds its own registry but does not
  re-require the processor files: it reads the classes the main Ractor
  already loaded (`~1 ms` for the 43 flavors; a `require` under a Ractor
  costs ~0.7 ms per path). A flavor the main Ractor never loaded is
  required normally. Indexes are still reloaded per Ractor: context is
  per-Ractor by design, so each Ractor pays for what it uses.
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

## Supported Rubies

Ractor paths are gated on `defined?(::Ractor)`: on engines without Ractor
(JRuby, TruffleRuby) the process has a single context and the gem behaves as
it did before per-Ractor state existed. CI runs the Ractor suite on the
supported MRI lines; the Windows Ractor scheduler is gated off
(`spec/relaton/ractor_spec.rb`).
