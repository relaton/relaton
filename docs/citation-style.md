# The CitationStyle declarative language

This document is the definition of the declarative language citation
styles are written in — the contract between the style instances (data),
the rendering engines (Ruby: `Relaton::Render::Iso690`; TypeScript:
`relaton-ts` `src/citation`), and the conformance corpus
(citation-testsuite). The engines hold **no styles, no vocabularies, no
i18n**: every rendering decision is data, and both engines evaluate the
same instances to byte-identical strings.

The language is the ISO 690 model made executable: a style instance
places the standard's data elements (clause 7) in each resource kind's
order (clause 8) through declared templates, name forms, and localized
strings.

## Instance anatomy

An instance is a YAML document loaded into the `CitationStyle` model
(`relaton-models` citation module; Ruby: `lib/relaton/render/iso690/style.rb`).

```yaml
name: "ISO 690 (JIS, ja)"     # human-readable instance name
language_version: "1.0"       # the citation-style language version (see Versioning)
family: iso690                # presentation family: iso690 | lncs | chicago | ieee-sa | apa
extends: author-date          # optional: named instances this one deltas over
requires: [some-engine-capability]   # engine capabilities addressed; a resolver
                                     # lacking one fails loudly, never mis-renders
scheme:      # the citation scheme (see below)
templates:   # the template map (see below)
per_type: [] # per-resource-kind template variants (see below)
sort_key: [] # reference-list sort rules
types: {}    # pack-declared taxonomy: wire type -> kind
rules: {}    # presentation-of-models selections: slot -> named engine rule
```

`extends` resolves at load with documented merge semantics
(`Style#merge_delta`): collections merge per key, scalars replace, and
cycles are rejected. A delta instance carries only what it changes over
its base.

### Scheme

```yaml
scheme:
  system: name-date           # the citation system
  shortFromReference: true    # in-text short form derives from the reference
  homeDocidType: []           # docidentifier types that make a record "home"
  defaultKind: ""             # kind for records the taxonomy cannot place
  nameForm:                   # how names are rendered (see below)
  locale:                     # style-localized strings overlaying the language pack
```

`nameForm` flags (all have engine defaults; a style declares only what
it departs from): `initials`, `initialsSeparator`, `initialsPeriod`,
`givenNameFirst`, `invertedAll`, `surnameUpcase`,
`subsequentSurnameUpcase`, `completenameUpcase`, `orgUpcase`,
`editorsMarked`, `loneEditorMarked`, `rolePlacement`, `listStyle`,
`creatorFallback`, `etalCount`/`etalDisplay` and the `inText*` et-al
forms.

### Templates

```yaml
templates:
  titleOpen: "_"        # emphasis marks around the title
  titleClose: "_"
  identifierMode: first # which docidentifier renders: first | all
  citation: "{{surname}} {{date}}"          # the in-text citation
  reference: "{{creator}}{{role}}. {{title}}. …"   # the reference-list entry
  name: "{{surname}} {{givenNames}}"        # a person name inside creator
  series: ""            # the series placeholder form
  uri: ""               # the URI form
  creators: ""          # the multi-creator join form
```

A template is a string of `{{slot}}` placeholders evaluated over the
field map the engine resolves for the record (`Fields#to_h`). Every
slot renders as a present/absent pair — an absent slot's placeholder
and its attached punctuation drop out rather than rendering empty. The
placeholder vocabulary is the ISO 690 clause 7 element inventory:
`creator`, `role`, `title`, `edition`, `medium`, `series`,
`production`, `date`, `size`, `extent`, `location`, `componentpart`,
`contributor`, `rights`, `relation`, `authorizer`, `uri`, plus the
name-level `surname`, `givenNames`.

### Per-type variants

```yaml
perType:
  - type: report        # wire type (the taxonomy maps it to a kind)
    home: true          # variant applies to home-docid records
    template: "…"       # overrides templates.reference for the kind
    short: "…"          # the short (container) form
    title: "…"          # the kind's title form (carries the whole emphasis)
    series: "…"         # the kind's series form
    production: "…"
    authorizer: "…"
    noPlace: true       # suppress the place placeholder
    fallbacks:          # slot -> literal when the record lacks it
      date: "n.d"
    creatorFallback: publisher_name   # the kind's creator when the record
                                      # names none: publisher_name |
                                      # publisher_abbrev (8.5, 8.6, 8.12 and
                                      # 8.13 require a creator, and the
                                      # organisation behind the resource is
                                      # its publisher in the data)
```

Variants merge per `(type, home)` key over `extends` chains: a child's
pattern for a key replaces the base's pattern for that key and keeps
the base's other patterns.

### Localization

Two layers, style instance winning over pack:

1. **Language packs** — declarative data per language
   (`i18n/<lang>.yml`; the TS mirror is the `PACKS` table). A pack
   carries `labels` (localizable strings: `edition`, `in`, `and`,
   `dateRange`, …) and `punct` (language-varying punctuation:
   `period`, `comma`, `openParen`, `productionSep`, …).
2. **The instance's `scheme.locale`** — localized strings the style
   declares, overlaid onto the pack at load. Connective attributes
   (`and`, `in`, `availableAt`, `noDate`, `noAuthor`) map to their
   label keys; arbitrary `labels`/`punct` merge verbatim.

`punct` is a language's punctuation profile, and it is the only place a
citation's separator characters come from: the engine joins a name list
or a locality group with `comma` followed by `separator-space`, and
cleans stacked separators up over `period`, `comma`, `colon` and
`semicolon`. A pack declares the characters of its own writing tradition
and departs from the ISO 690 Latin set (`.` `,` `:` `;` `(` `)`, a space
after a separator) only where that tradition differs — the Japanese pack
declares JIS Z 8301's, whose comma is the 読点 `，` U+FF0C and whose
separators take no space after them, so a Japanese citation reads
`巻8，1号` and not `巻8, 1号`. The bracket pairs
(`openParen`/`closeParen`, `openSquare`/`closeSquare`,
`openTortoise`/`closeTortoise`) and the 引用符
(`openQuote`/`closeQuote`) are declared in the same subtree, a reference
nesting them in that order. No separator is decided by the script of a
label, and none is written in an engine rule.

Templates inside labels carry one substitution: `{{ var1 }}`, populated
with a runtime number. The edition cascade is the worked example —
rendering an edition number N tries, in order: the worded label
`edition_N` ("first edition"), the `edition_ordinal` template
(`第N版`), the `edition_cardinal` template, and only then the Latin
ordinal form (`Nth ed.`). A specific label outranks a template that
would apply to any number. Worded editions are document editions
(monograph, component part, serial part, report, standard, and the
cartographic, audiovisual, graphic, music and archival kinds); programs
and datasets read a numbered build as `version N`; an edition given in
words stands as given ("Enterprise edition").

## Parsing: the inverse direction

The language is ISO 690 made executable in both directions. A reference
string is read back into the clause 7 data elements of its resource
type, in that type's clause 8 order — the same order a style's
templates place the elements in.

- **The grammar** (`lib/relaton/render/iso690/grammar.rb`) holds
  clause 8's element tables for every type of information resource:
  each element with its name, its clause 7 subclause, the table's
  status (required, conditional, optional) and the engine slot that
  renders it. An element the engine does not yet model keeps its row
  and carries no slot. Two placements follow the standard's own text
  rather than a table's row: the date of citation closes the reference
  (7.7: the date viewed follows the link used), and a report's series
  follows the date (8.11's examples). The ISO 690 packs' per-kind
  templates are checked against these orders, and the default pack
  carries every required element of every kind it renders.
- **The parser** (`Relaton::Render::Iso690::Parser.parse(string, kind:)`)
  walks the kind's order; each element recognises the form its renderer
  produces — the creator before the title's emphasis, the title with a
  standard's designation leading it, the medium in brackets, the
  status, the edition, the series with its number, the place and
  publisher, the date, the numeration and pagination, the identifiers,
  the location and the viewed date. A reference may cite an element
  where its table does not place it (the standard's own examples do):
  the self-identifying elements are then read wherever they stand,
  never claiming text another element owns.
- **Nothing is lost silently.** The result carries each element as
  rendered and as a typed value (`designation`, `host_creator`,
  `volume`, `year`, …); text no element claims is returned as the
  residual — an element the engine does not model yet (a subsidiary
  creator, a distributor) surfaces there.
- **Round trip.** The parsed elements are template fields under their
  slot names; evaluating the same template over them reproduces the
  reference string. The spec suite asserts this over the standard's own
  examples and over every kind's rendered form.

The parser reads a reference; it does not reconstruct a Relaton item.
Names are read as the style rendered them, not decomposed — the typed
model, never a rendered string, is where name parts come from.

## Resolution semantics the language assumes

These engine contracts are part of the language contract — an instance
written against them renders identically on any conforming engine:

- **One citation language.** Localizable values resolve to the
  variants declared in the render language; when none match, all
  variants are eligible. There is no default-language preference.
- **The kind taxonomy.** Every record resolves to a kind (monograph,
  component part, serial part, article, continuing, online, report,
  …) through the engine's table, preceded by the instance's `types`
  declarations; records the taxonomy cannot place take
  `scheme.defaultKind`.
- **Identifiers.** `identifierMode` selects which docidentifier
  renders; internal identifier types never surface. A standard is its
  own kind (clause 8.11.1): its designation — every `primary`
  identifier, or its first identifier when none is primary, a joint
  publication's separated by "|" — leads the title inside its emphasis,
  and the identifier list that follows carries only the schemes that
  stand beside a designation (ISBN, ISSN, DOI); the designation's own
  alternates and its URN never repeat there (7.11). A standard has no
  "Report no." numeration. Other types keep every identifier.
- **Emphasis.** Analytic titles (component part, serial part) are not
  emphasised; the host or serial carries the emphasis. A kind's
  `title:` form, when declared, carries the whole emphasis including
  any inline markup the style wants.
- **Medium designation.** The bracket closes the title it describes —
  `_Title_ [online].` — so the element carries the space that joins it:
  a template writes `{{title}}{{medium}}.` where the table places the
  medium right after the title, and `{{medium}}.` as its own slot where
  the table places it later (after a host, a service, an edition).
- **The clause 7 elements beyond the composition.** A creator's public
  identity follows the name within the creator ("GORDON, Dexter [ISNI
  0000 0001 1948 6061]"); the subsidiary creators — every role beyond the
  principal ones, translators, adapters, readers — are the `contributor`
  slot, named in the direct order with their role ("Alexander POPE
  (translator)"); the principal roles are authors, editors, and for the
  tables that say so composers, photographers, artists and performers.
  `rights` renders the copyright line and the licence from the model's
  `copyright` and `license` ("© 2005 PEN American Center. License: CC BY
  4.0"). `relation` renders each relationship of the model as a labelled
  embedded reference ("Translated from: LAOZI. _Tao Te Ching_.") — the
  label is the relation's description, or its type as the language pack
  names it (`relation_<type>`), or the type read as words; the related
  resource renders as a reference in its own right, its own relationships
  left out; the host of a component part is not repeated. A distributor,
  a surrogate and the type-specific elements have no data behind them in
  Relaton and stay unrendered.
- **The resource kinds.** Every type of information resource of clause 8
  is a kind: the nine beyond the monograph, the standard, the report,
  the patent, the serials and their parts and the web document —
  programs (8.5), cartographic materials (8.6), audiovisual resources
  (8.7), art and graphic material (8.8), music (8.9), archival materials
  (8.12), datasets (8.13), social media posts (8.15) and unpublished
  works (8.16) — reached through the wire types `software`, `map`,
  `audiovisual`/`film`/`video`/`broadcast`, `music`, `archival`,
  `dataset`, `message` and `unpublished`; art and graphic material has
  no wire type and is declared through `types`.

## Conformance

The corpus is [citation-testsuite](https://github.com/relaton/citation-testsuite):
`records/<name>.json` (a Relaton item as loose data) and
`golden/<name>.json` (style family → expected string). Both engines
assert the golden strings verbatim; a rendering changes only with a
deliberate change to an engine or instance, reviewed, with the golden
commit alongside — **a golden never changes silently**. A style family
is added to the corpus only when both engines can render it.

The JIS families (`jis-en`, `jis-ja`) demonstrate the contract's full
reach: one record, six families, byte-identical across Ruby and
TypeScript — including the CJK punctuation, the 第N版 edition forms,
and per-language title selection.

## Distribution law (SSOT)

Style instances are declared once and consumed by every engine. The
canonical pack set lives with the schema layer (relaton-models
`citation/`); engines resolve instances through it and **must not
vendor copies** — a vendored instance is a layer declaring what the
schema layer declares, and it will drift. (relaton-ts currently vendors
`src/citation/styles/*.yml` into a generated bundle; replacing that
with consumption of the canonical pack is the tracked follow-up,
together with the LML expression of this language under
lutaml-model#1033 — the style language is the cross-language
declaration export's pilot domain.)

## Versioning

The language is versioned by the `language_version` attribute on the
instance, alongside `name`:

```yaml
name: "ISO 690 (name and date)"
language_version: "1.0"   # the language version the instance is written against
```

The current language version is **1.0** — the state of this document
when the attribute landed. An engine rejects, at load, an instance
naming a version it does not speak (Ruby:
`Style.load` → `ArgumentError`); an instance naming no version is the
pre-versioning generation and loads unchanged. A breaking template or
scheme change advances the version, and instances rewritten for it
declare the new one; an engine that gains the new version may keep
speak-side loading of the older line only as long as it can render it
byte-identically. The git history of this document remains the record
of what each version means. `requires` continues to state engine
capabilities, which are orthogonal to the language version.
