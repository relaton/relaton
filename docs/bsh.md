= BSH flavor

Relaton::Bsh cites the nautical publications of the Bundesamt für
Seeschifffahrt und Hydrographie (BSH): the Nordsee-Handbuch, the
Leuchtfeuerverzeichnisse, the Handbuch Nautischer Funkdienst and the
other BSH-Nr. series.

== Identity

Identifiers are `Pubid::Bsh`: the publisher token "BSH " and the
BSH-Nr. (e.g. "BSH 20061"). The processor claims `^BSH\s` via
`@defaultprefix`, and sources its global prefix from
`Pubid::Bsh.prefixes`.

== Dataset

relaton-data-bsh (https://github.com/relaton/relaton-data-bsh) — one
record per publication edition, `id:` the parseable Pubid::Bsh form
(`BSH 20061`). `index-v2.yaml` and `index-v2.zip` map each BSH-Nr. to
its record under `data/`. The consumer reads the published zip through
`Relaton::Index` with `pubid_class: ::Pubid::Bsh::Identifier` and
fetches the matching record from the raw GitHub endpoint.

== Docidentifier

`Relaton::Bsh::Docidentifier` soft-parses `content` into a Pubid::Bsh
identifier (non-BSH identifiers such as ISBN and ISSN leave `@pubid`
nil and round-trip as plain content).

== Ext

`Ext` adds the catalogue fields `format`, `price`, `completed_with`,
`publisher_ref` and `note`. The grammar is
`grammar/relaton-bsh.rng` (with its `relaton-bsh-compile.rng` wrapper).
It extends the base `BibDataExtensionType`, so each `ext` must have
`doctype` and `flavor`.
