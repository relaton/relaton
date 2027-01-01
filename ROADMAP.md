# Relaton roadmap

The goal state: **any standards reference, in any dialect, resolves to an
authoritative, versioned, provenance-carrying record — online or offline, in
any implementation — and renders faithfully in any house style.**

Seven layers. Each names its owner repo, the work, and the acceptance test.

## 1. Identifier semantics (pubid + flavors)

- [x] Formal identifier model: components, equivalence, and canonicalization
      written down as a spec (docs/identifier-model.adoc), one section per SDO
      family — identifier behavior is currently code with laws, not a
      specification with proofs.
      Delivered: docs/identifier-model.adoc (component model, Laws 0–4,
      equivalence-as-data requirement, a section per family).
- [x] Property-based tests as enforcement: parse(render(x)) == x,
      render(parse(x)) == render(x), exclude/parse idempotence, === antisymmetry
      — executed over every flavor's **full published corpus**, not fixtures.
      Delivered: spec/corpus/ (Laws 0, 1a, 1b, 2, 4 over every flavor with a
      published index), `rake spec:corpus`, and the nightly corpus workflow
      with deterministic slices and per-law known-failure manifests.
- [x] Cross-SDO equivalence as DATA: joint publications, adoption chains
      (ISO → EN → BS EN), and variant spellings move from per-flavor logic into
      equivalence tables the resolver consults.
      Delivered: data/equivalence/adoption-chains.yaml carries the chain
      patterns, the explicit equivalences (the ISO/IEC 17025 ladder, the
      ISO/IEC ~ IEC/ISO ordering, the IETF-prefixed RFC variant) and the
      adoption ladders; lib/relaton/equivalence.rb loads them (callers
      register more), and Db#fetch_equivalent walks .related_for on a total
      miss — the canonical walk downward plus the generated ladder upward.
      Declaring a relation used in resolution is the rule (Law 3,
      docs/identifier-model.adoc §3); the per-flavor prefixed-spelling
      normalizations that still parse directly are dual-served, with the
      table as the declared record.
- [ ] The hard grammar edges each carry a pinned spec (OMG slashes and glued
      beta labels, ITS hyphens, NIST stage suffixes, the 30 non-trivial OMG
      acronyms).
      Pinned: OMG slashes/glued beta (pubid#548), NIST stage suffixes, the OMG
      acronym catalogue, and the NIST bare-number `nA`/`nB` family
      (pubid#555 — fixed by the #585/#586 wave, α.51; corpus fidelity
      dropped 181 → 3). Still open: the residual nA classes the corpus
      tracks — the fused word-suffix forms (`NCNnR`/`PERMInS`/`BFRnL`)
      fail render(parse(x))==x, and 194 rows fail Law 1b on the nA token's
      structural placement (parse structure ≠ deserialized row shape; the
      grammar itself parses and renders) — see
      spec/corpus/known_failures/nist-*.txt — and CRPL `indx` (pubid#557),
      which no longer appears in the current corpus rows. "ITS hyphens" has
      an identity: ITS-90 is the BIPM document that defines the
      International Temperature Scale of 1990, so the hyphen edge is the
      BIPM document-reference form (the BIPM flavor's grammar reads it as
      a document name, not a scale spelling) — the current BIPM v2 index
      carries no ITS rows, so the edge is latent until BIPM data adds them.

## 2. Ingestion (data repos + flavor DataFetchers)

- [x] Source-capability matrix per SDO: what each source can
      enumerate / enrich / fetch, including stage coverage (CSRC carries
      drafts; the NIST-Tech-Pubs MODS does not — probed 2026-10-19).
      Delivered as docs/source-capability-matrix.adoc (static audit,
      2026-10-20).
- [x] Incremental crawls: the whole fleet keeps its data tree between
      runs.
      Mechanism delivered (relaton#328): `force_write` skips byte-identical
      records, `prune_unwritten` removes stale files behind a 90% guard, and
      `fetch(prune: true)` keeps the tree. Migrated: nist (the pilot,
      relaton-data-nist#34), itu, itu-r, cie, ecma,
      etsi, jis, oasis, ogc, xsf, jcgm (index-zip clearing restored for the
      shared zip step), ccsds (opts threading) and plateau (two sources
      share one fetcher, pruned once at the end) — verified live by the
      ecma/xsf/jcgm canary crawls. Also migrated: w3c and bipm (relaton#353;
      the bipm multi-source crawl uses the plateau instance pattern,
      relaton-data-bipm#40) and iec — publications and projects
      (relaton#356). iho needs no migration: its crawler is index-only
      (documents arrive by PR; there is no fetch to wipe). Ghost-row
      reconciliation on the API side: relaton-api-js#81, piloted on ietf
      (-145,705 rows) and 3gpp (-101,516 rows), automated on the weekly
      sweep. Content-hash diffing remains the future refinement direction.
      Scope of that refinement (per-fetcher update-semantics audit,
      2026-10-23): a digest ledger keyed per enumeration entry is sound
      only where the entry determines the record. Flat-list flavors
      (3gpp, iso, itu, ieee, ecma, etsi, jis, ogc, oasis, calconnect, cie,
      iana, jcgm, bipm, nist) qualify where the entry carries a change
      token; a per-item detail fetch whose content the entry does not
      bound must keep fetching (or the entry must gain a token) — the
      existing `force_write` byte-skip already covers their write cost.
      Relation output must stay OUTSIDE the skip: ietf links
      updates/updatedBy neighbors across the whole sorted set and ccsds
      discovers translations by cross-record index queries, so a new
      neighbor changes records whose own source never moved — the global
      relation pass runs after the skip, every run. plateau walks versions
      contained in its own entries, so the digest covers it; w3c walks
      versions through realized links — separate fetches the entry does
      not bound — and is not qualified as coded; iec's HAPI/Projects
      feeds are API-side deltas and need no ledger.
      Mechanism delivered (2026-10-24): `Core::DataFetcher` carries the
      ledger — a tracked `.digests.yaml` sidecar (key → entry digest +
      file), the `digest_ledger:` opt on ::fetch, `#unchanged?`/`#note_
      digest` for the fetch loops, and a prune-aware save that keeps only
      entries whose file the run owned, so fresh CI clones still skip and
      deleted records drop out. ogc is wired as the first qualified
      flavor (its list entries carry the whole record payload; its writes
      moved to `force_write`). The remaining flat flavors' enablement
      rides the same audit per fetcher.
- [x] Tombstones: withdrawn/delisted documents get markers instead of silent
      deletion.
      Delivered in the shared Crawler workflow (relaton/support#88):
      tombstones.yaml records id/file/timestamp/run for files git reports as
      deleted, and drops a marker when the same path is republished.
- [x] Per-record provenance: source, release tag, crawl timestamp on each
      record or sidecar.
      Delivered as the per-run sidecar provenance.json (repository, workflow,
      run id/attempt, source revision, crawler command, crawled_at) written by
      the shared Crawler workflow; flavor source URLs are in
      docs/source-capability-matrix.adoc, and tombstones carry their own
      timestamps.
- [x] Source-health dashboard + freshness SLAs — staleness is observed, not
      discovered (ITU-R sat dead for months before anyone measured it).
      Delivered: `bin/check-data-pages --freshness` (relaton/support#87) and
      the scheduled data-health workflow, which reports every data repo's
      machine-index age in the job summary and fails past a 48 h SLA.
- [x] ITU-R: headless-browser path (the CIE Ferrum machinery is the
      in-repo precedent) or the engagement outcome; the crawler's daily red
      ends.
      Decision: the server-rendered /pub + /rec crawl is the path; no headless
      browser is needed. The daily red was the data repo's stale rubyzip pin
      (relaton-data-itu-r#9). Verification run 39413400304 crawled, committed
      and pushed 5,427 files (commit 41d264f8) and refreshed index-v2.

## 3. Discovery (api + store)

- [x] Ingest reconcile/prune: the flavors doc_count counted stale rows left by
      earlier ingest generations (ietf held ~322k rows against a ~180k
      corpus — churned internet-drafts), and those ghost rows served
      searches (including stale component data). Delivered
      (relaton-api-js#81): every ingest chunk stamps documents.ingested_at;
      POST /admin/reconcile/:flavor {before} deletes the rows the current
      generation never re-stamped (docids included, FTS delete-trigger
      keeps search in step, doc_count recounted); the weekly sweep
      reconciles every flavor automatically when all its legs succeed.
      Pilot: ietf re-stamp + reconcile (2026-10-22).

- [x] Cross-flavor query layer: filter/search by pubid components and relaton
      fields (the component-search requirement), pagination, facets.
      Delivered: the D1 documents table carries parsed pubid components
      (publisher/number/part/edition, indexed; migration 0005), the search
      engine filters on them case-insensitively alongside the relaton fields,
      with pagination and facets (relaton-api-js#68, deployed). The columns
      were silently NULL fleet-wide until relaton-api-js#78 — the published
      pubid 1.15 line cannot parse NIST/IEEE/ITU identifiers and answers no
      to_hash — so the fleet was re-ingested from the pubid 2.0 line to
      populate them.
- [x] Stable record URIs; content negotiation: YAML / JSON / CSL-JSON /
      BibTeX / RIS / RDF.
      Delivered: `/collections/{c}/entries/{key}` is the stable record URI and
      `export.{bib,ris,csl.json,jsonld}` the negotiation surface
      (relaton-api-js#71/#72); RDF is schema.org JSON-LD from relaton-ts#17,
      live since relaton-ts 0.1.5 regenerated the schema with the IETF
      `stream` series type (relaton#342) that previously failed 9,828 IETF
      exports.
- [x] Pre-publication (draft) records for IEC.
      Delivered: the Harmonized API's /harmonized/projects endpoint answers
      the same OAuth key as publications (relaton/relaton#345), and
      Relaton::Iec::ProjectFetcher (relaton#347) crawls it as a second
      source in relaton-data-iec — 32,719 in-development records with the
      stage lifecycle (CURRENT/CLOSED/PLANNED, stageCode + harmonized
      stage) and typed relations (amends/corrects/replaced-by/revised-by/
      merged-into/split-from/interprets, publications as successors).
      Drafts resolve in api.relaton.org search next to their published
      siblings.
- [x] The CF worker/API migration completes this layer.
      Delivered: api.relaton.org is served by Cloudflare Workers (`server:
      cloudflare`), the relaton-api-js ingest workflow is green, and the
      worker serves the collections / manifest / entries / search contract.

## 4. Graph integrity

- [x] Relation-coverage audit per SDO: what sources volunteer vs what exists.
      Delivered as docs/relation-coverage.adoc: 552,484 published records,
      42% with relations, 39% with status, bimodal per source; the adoption
      edges and the no-relation sources are called out.
- [x] Adoption chains resolvable end-to-end (ISO → CEN → national) with
      bidirectional edges.
      Delivered: downward, pubid's adopted identifiers recurse `#root` to the
      base document (EN ISO 1388 and BS EN ISO 1388 both root to
      InternationalStandard ISO 1388); upward, the tables' adoption ladders
      generate the national forms of a base and the resolver walks them on a
      miss (Equivalence.related_for, spec/relaton/equivalence_spec.rb).
- [x] Family/edition/all-parts views as first-class objects; edge round-trip
      laws (relations survive serialize/deserialize) tested like record
      round-trips.
      Views: `Relaton::Index::Type#family` + `Family#editions`/`#parts`
      (relaton#330). Edge laws: every relation type through YAML and XML,
      bidirectional pairs (relaton#324).

## 5. Render fidelity

- [x] Close the CitationStyle model-vs-code gaps (the known set).
      Delivered by relaton-render: the engine consumes relaton-models
      CitationStyle instances (Style < Lutaml::Model::Serializable), the
      family packs ship (author-date, chicago, apa, ieee-sa, lncs, jis-en/ja,
      with delta extends and requires capabilities), citation/reference
      TemplateMap, disambiguation rules, the bibliographic index renderer
      and i18n as data. Suite green. Sole residue: the CSL importer (gap 8,
      styles-as-data downgrade direction) — its own session.
- [x] CSL-JSON conformance as a tested contract.
      Delivered in relaton-ts: the renderer emits only CSL-JSON fields and
      types, routes editors/performers to their own fields, maps DOI/ISBN/ISSN,
      and `test/csl_conformance.test.ts` pins the invariants.
- [x] Golden render corpora per SDO house style.
      Delivered in relaton-ts: six SDO records (ISO, IEC, IEEE, ITU, NIST,
      IETF) × ISO 690 / Chicago / APA, with reviewed goldens
      (relaton-ts#18).

## 6. Data reproducibility

- [x] Content-addressed dataset releases: versioned, hashed dataset artifacts
      per data repo.
      Delivered: every changed index zip gets `index-vN.release.json` beside
      it (sha256/bytes/count/generated/source_revision/run_id) in the same
      commit (relaton/support#89); the machine-index manifest carries the same
      address (relaton#321).
- [x] Consumer-side pinning: a dataset lockfile so compilations reproduce
      years later.
      Delivered: `Relaton::Index::DatasetLock` captures the manifest's
      sha256/bytes and verifies a fetched artifact byte-for-byte; the lock is a
      lutaml-model YAML file.
- [x] The machine index publishes per-release manifests alongside the rolling
      branch.
      Delivered: the crawl commit carries `index-vN.release.json` next to the
      rolling `index-vN.zip`, so the release record and the artifact it
      describes are immutable together in history (relaton/support#89).

## 7. Conformance culture

- [x] Shared Ruby/TypeScript conformance suite: the identifier and retrieval
      contracts both stacks execute (pubid parse/render/hash; index
      read/search).
      Delivered: the identifier half is the pubid-testsuite corpus, executed
      by the Ruby conformance workflow and pubid-ts's corpus tests (both
      green); the retrieval half is conformance/retrieval/ — one fixture
      pack (14 rows, 18 cases pinning the amendment layer, the strict-part
      trap, the co-publisher prefix rule, stated defaults and
      type-in-identity) executed by the Ruby executor
      (spec/conformance/retrieval_spec.rb) and pubid-ts's
      retrieval-conformance test (CI clones relaton/relaton for it), both
      green on identical expectations.
- [x] Grammar-level property fuzzing per flavor.
      Delivered in the corpus suite (relaton#329): a deterministic sample per
      flavor, one component omitted at a time, mutation re-parsed and required
      to render stably; known-failure manifests.
- [x] Fixture coverage metrics: per-SDO corpus coverage reported in CI.
      The corpus workflow reports each flavor's deserialized-row count
      against its full published index in the job summary.

## Open workstreams (already in flight)

- [x] relaton#313/#314: the NIST CSRC supplement is merged — verify the data
      repo's next crawl brings stage-typed rows (NIST FIPS 197 ipd resolves to
      its own record); deliver the NIST engagement letter for historical
      drafts (write-up on relaton#313).
      Verified: relaton-data-nist v2 publishes 267 `ipd` rows, including
      data/nist-fips-197-ipd.yaml with docid `NIST FIPS 197 ipd`; live
      resolution was verified when relaton#318 merged. The engagement letter is
      an external communication the owner delivers.
- [x] relaton#75: the ITU-R source decision (see layer 2).
      ITU decommissioned the RunSearch enumeration API the ITU-R crawler
      used — no anonymous replacement exposes the corpus (researched live,
      relaton#75). Runtime lookups are unaffected (rec.aspx//pub paths);
      the daily failing cron is paused (relaton-data-itu-r#12) pending a
      replacement source or an owner-scoped harvester decision.
- [ ] isodoc#842 waits on pubid 2.0.0 final.
