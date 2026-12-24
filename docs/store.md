# Store protocol (relaton#555)

The Ruby usage library's store layer: the store protocol of `Lutaml::Store`
(`Lutaml::Store::Protocol`, built into `lutaml` since 0.12.23) against api.relaton.org
(relaton-api-js#160). It is the local-first composition of the LML-first
SSOT chain (relaton/relaton-models#85):

- **models** — the relaton model classes, in process, no network;
- **store** — a local `Lutaml::Store::Protocol::Store` (adapter + journal);
- **api** — the remote tier, through `Relaton::Store::RemoteAdapter`.

## The wire contract

Keys are the documents' canonical keys (`documents_v2.key`) — the same key
the local `Db` cache and `Db::ApiResolver` use, so the cloud path and the
local store share one key space (relaton#548). Values are the document JSON
(the LML model serialization the API stores). A digest is `sha256:<hex>`
over the value's canonical serialization — `Lutaml::Store::Protocol.digest`
(`Lutaml::Store::Protocol.canonical_bytes`: a String is its bytes, nil the
empty string, a Hash/Array the compact JSON with keys sorted by code point,
anything else its `to_s`).

## RemoteAdapter

`Relaton::Store::RemoteAdapter` (lib/relaton/store/remote_adapter.rb) is the
HTTP mapping of `Lutaml::Store::Protocol::RemoteAdapter` against the API's
`/v3/store` endpoints (relaton-api-js `docs/store-protocol.md`):

| Call | HTTP |
|---|---|
| `get(key)` | `GET /v3/store/objects/{key}` → 200 value \| 404 → nil |
| `get(key, if_changed: d)` | `If-None-Match: "d"` → 304 → nil |
| `digest(key)` | `HEAD` → ETag (the digest) \| 404 → nil |
| `put(key, value)` | `PUT` (admin token) |
| `put_if_unchanged(key, value, d)` | `If-Match: "d"` (\| `If-None-Match: *` when d is nil) → 412 → `ConflictError` |
| `delete(key)` | `DELETE` (admin token) → 204 \| 404 → false |
| `journal(since:)` | `GET /v3/store/journal?since=` → NDJSON `JournalEntry` list (follows `Link: rel="next"`) |
| `state` / `generation` / `head_seq` | `GET /v3/store/generation` → `{generation, head_seq}` |
| `key_digests` / `keys` | `GET /v3/store/keys` → `[{key, digest}]` (walks `next_cursor`) |

The base URL defaults to `Relaton::Db.configuration.api_host`; `token:`
carries the admin bearer token for the write half. Transient 429/503 on
GET/HEAD are retried (like `Relaton::ApiClient`); a non-2xx the operation
does not treat as a protocol result raises `Relaton::Store::Error` with
the status.

## Sync

`Relaton::Store::Sync` (lib/relaton/store/sync.rb) keeps a local
`Protocol::Store` in step with the remote, in both directions, under the
derivation law:

- **Within a generation**: the journal tail is applied
  digest-conditionally — a remote `put` whose digest equals the local digest
  is skipped (the conditional GET answers 304); a differing digest is
  fetched and stored; a remote `delete` removes the local key unless it is
  already gone.
- **Across a generation mismatch** (the local store holds another epoch, or
  a generation marker arrives with a new epoch): the corrected generation is
  adopted wholesale — the remote key listing replaces the local key set
  (locals the listing does not name are ghosts and are deleted), every
  differing digest is fetched, and records are never merged across epochs.
- **Pushing local changes**: each changed key's latest local journal entry
  is sent as a digest-conditional write based on the digest the change
  replaced (`put_if_unchanged` / conditional delete). A 412
  (`ConflictError`) means the remote moved concurrently; the local write
  wins (last write wins) and the push retries once against the current
  remote digest. Remote-applied journal entries are not echoed back.

The cursor state is a plain Hash (`"remote_generation"`, `"remote_seq"`,
`"local_seq"`) the caller persists:

```ruby
local = Lutaml::Store::Protocol::Store.new(adapter: Lutaml::Store::Adapter.resolve(:filesystem))
sync = Relaton::Store::Sync.new(local: local,
                                remote: Relaton::Cloud.store,
                                state: state)
sync.sync   # push local changes, then pull the remote journal
```

## Cloud

`Relaton::Cloud.store` builds the adapter and `Relaton::Cloud.store_fetch`
reads one store object by its canonical key and deserializes it into the
caller's model class (the protocol's value is the document JSON). The
legacy manifest/collection sources (`Relaton::Cloud.source`, `read`,
`get`, `fetch`, `pull`) stay for the `/collections` endpoints; the store
protocol is the cloud path's canonical key space.

## Vectors

`spec/relaton/store/store_canonical_vectors.json` pins the canonical
serialization and digest of a set of values — the same fixture the
TypeScript usage library tests against (relaton-ts#28). The Ruby side
asserts `Lutaml::Store::Protocol.canonical_bytes` and `.digest` against it
in `spec/relaton/store/canonical_vectors_spec.rb`.
