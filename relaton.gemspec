# frozen_string_literal: true

lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "relaton/version"

Gem::Specification.new do |spec|
  spec.name          = "relaton"
  spec.version       = Relaton::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Relaton: bibliographic references to technical " \
                       "standards — database, registry, cache, and every " \
                       "flavor in one gem."
  spec.description   = <<~DESCRIPTION
    Relaton is the database, registry, and cache for bibliographic references
    to technical standards in the Relaton/XML bibliographic model. It provides
    the Relaton::Db API, a registry that lazily loads each standards-body
    flavor (ISO, IETF, NIST, IEC, …) on first use, and a file-based cache.

    Every flavor ships inside this single gem — `gem install relaton` gives you
    the full multi-flavor setup, with flavor code loaded on demand via autoload.
    The CLI (relaton-cli) is a separate gem.
  DESCRIPTION

  spec.homepage      = "https://github.com/relaton/relaton"
  spec.license       = "BSD-2-Clause"

  spec.bindir        = "bin"
  spec.executables   = ["relaton"]
  spec.require_paths = ["lib"]
  spec.required_ruby_version = ">= 3.3.0"

  # Explicit globs (the repo root holds more than the gem); grammar/ and spec/
  # are test-only and intentionally excluded. Per-flavor CLAUDE.md/README.adoc
  # sit in lib/relaton/<flavor>/ as dev docs and are excluded from the gem (the
  # root README.adoc still ships, added explicitly below).
  lib_docs = %w[CLAUDE.md README.adoc]
  spec.files = Dir.glob("lib/**/*") + Dir.glob("data/**/*.yaml")
                  .select { |f| File.file?(f) && !lib_docs.include?(File.basename(f)) } +
               Dir.glob("bin/**/*").select { |f| File.file?(f) } +
               %w[LICENSE README.adoc].select { |f| File.file?(f) }

  # Union of every flavor's external runtime dependencies (relaton-* siblings
  # are now internal). Conflicting pins reconciled to the tightest constraint.
  spec.add_dependency "addressable", "~> 2.8"
  spec.add_dependency "algolia", "~> 2.3.0"
  spec.add_dependency "base64", "~> 0.3"
  spec.add_dependency "bibtex-ruby", "~> 6.2"
  spec.add_dependency "cnccs", "~> 0.1.1"
  spec.add_dependency "concurrent-ruby", "~> 1.0"
  spec.add_dependency "sqlite3", "~> 2.10"
  spec.add_dependency "csv", "~> 3.3"
  spec.add_dependency "faraday", "~> 2.7"
  spec.add_dependency "ferrum", "~> 0.17"
  spec.add_dependency "gb-agencies", "~> 0.0.1"
  spec.add_dependency "graphql", "~> 2.3"
  spec.add_dependency "graphql-client", "~> 0.23"
  spec.add_dependency "ieee-idams", "~> 1.20.2"
  spec.add_dependency "iso639", "~> 1.4"
  spec.add_dependency "isoics", "~> 0.1.6"
  spec.add_dependency "loc_mods", "~> 0.3.0"
  spec.add_dependency "logger", "~> 1.6"
  # Declared explicitly even though w3c_api pulls it in: lib/relaton/w3c rescues
  # Lutaml::Hal error classes by name, and ForbiddenError (403, the W3C
  # rate-limit signal) only exists from 0.2.5 — w3c_api's own `~> 0.2.1` would
  # happily resolve to an older one and NameError at rescue time.
  # 0.2.8 parses JSON bodies itself (yeptris) — the pin that dropped
  # json < 3 depends on it.
  spec.add_dependency "lutaml-hal", "~> 0.2.8"
  # singular_tolerance (relaton#301) fixed since 0.8.113 (lutaml-model#971);
  # the fleet convention floors at the latest patch. 0.8.171 selects the
  # bundled yeptris engine for YAML/JSON by default (no folding of long
  # strings); the YAML fixtures are written in that form (relaton#523).
  # 0.12.84 compiles derived reader-backed attributes into the Leptris XML
  # plan (lutaml#2150) and fixes plan serialization of delegated model
  # instances (lutaml#2156). Relaton::Bib::Bibdata/Bibitem and the flavor
  # Ext classes declare schema_version with `method: :get_schema_version`,
  # so their XML plans previously opted out with `derived` (relaton#1019).
  spec.add_dependency "lutaml", "~> 0.12.84"
  spec.add_dependency "liquid", "~> 5"
  spec.add_dependency "thor"
  spec.add_dependency "thor-hollaback"
  # Bundled gems required directly by lib code: uri (plateau/sdo/fetchers), singleton (sdo/db/registry) (metanorma/metanorma#669)
  spec.add_dependency "uri"
  spec.add_dependency "singleton"

  spec.add_dependency "niso-jats", "~> 0.3.4"
  spec.add_dependency "moxml", "~> 0.6.55"
  spec.add_dependency "leptris", "~> 1.10.1"
  spec.add_dependency "parallel", "~> 1.26"
  # Numeric capture editions (ruby#361): 1.3.114 records the artifact
  # edition as the integer 2 and carries the edition-2 whitespace-class
  # glue fix, and pubid 2.0.0.pre.alpha.65 re-bakes every artifact at it
  # and requires >= 1.3.114. A runtime older than the release rejects the
  # numeric edition it does not implement, so the floor names 1.3.114
  # for bundles that depend on relaton.
  # parsanol's bind-coverage check (added in 1.3.127 for
  # parsanol-ruby#427, BS 9113 raw-bound captures) looks for the capture
  # name among the bound keys, not the binding's path leaf, so every
  # capture bound under another name raises BindError — all of
  # Pubid::Oiml.parse ("doc_number" -> "number"). 1.3.127/1.3.128 shipped
  # broken and fresh resolutions of the old `~> 1.3.124` floor picked
  # them up (relaton#439); 1.3.129 carries the fix (parsanol-ruby#435)
  # and drops artifact edition 1, so the floor names the fixed line and
  # the interim cap is lifted.
  spec.add_dependency "parsanol", "~> 1.7"
  # Precono is the shared diagnostics + logging-channel contract
  # (relaton#978, metanorma#2078): frozen, Ractor-shareable Diagnostic,
  # Channel and LogEvent value objects. 0.1.2 carries the schema 0.2
  # runtime (abstract Location, JSON-LD keywords, canonical JSON); the
  # floor names it because relaton's profile targets schema 0.2
  # (relaton#981).
  spec.add_dependency "precono", "~> 0.1", ">= 0.1.2"
  # 2.0.4 carries the IHO series identity components (year/volume/issue,
  # pubid#635/#637) that the relaton-data-iho re-key (relaton#407) keys on;
  # a runtime older than the release rejects the components it does not
  # implement. 2.0.5 re-bakes every artifact at parsanol edition 2 — the
  # IHO component-model wave (relaton#440) — and parsanol 1.3.129+
  # rejects edition-1 artifacts, so the floor names 2.0.5 beside the
  # parsanol floor. 2.0.9 reads the SAE codes of SAE's Crossref deposits
  # (pubid#665: month, part, revision, amendment); the SAE index rows carry
  # those components, so an older runtime cannot read relaton-data-sae.
  # 2.0.21 parses the PLATEAU Handbook volume label (本編 / 本編＋付録) that
  # the Plateau Handbook #00 ids carry; an older runtime cannot parse them.
  # It also reads the SDOs' printed spellings a user cites: NIST
  # "FIPS PUB <n>" and ECMA "ECMA-262 Edition 5.1" (pubid#697, #698;
  # metanorma-pdfa#114). Older runtimes raise a parse error on them.
  # 2.0.22 gives a bare "FIPS <n>" the NIST publisher (pubid#704), so it
  # equals the "NIST FIPS <n>" rows NIST's search_filter compares with ==,
  # and renders NIST FIPS in the official "FIPS PUB <n>" face (pubid#705).
  # On 2.0.21 a bare FIPS citation answers "Not found".
  # 2.0.25 parses the WES English edition (`WES 1112(E):2022`), `WES TR`
  # and `WES TS` (pubid#716, relaton-jis#18); an older runtime leaves 14
  # of the 104 WES records out of the relaton-data-jis index.
  # 2.0.44 carries Pubid::Arxiv (pubid#753, relaton#42), the identifier
  # class the arXiv flavor keys its cache and routes with; an older
  # runtime has no arXiv grammar, and the processor cannot load. It also
  # carries `Pubid::Eu` (pubid#752), the EU flavor's cache key and index
  # rows (relaton#44). 2.0.46 parses the ELI subtypes CELLAR gives
  # (`reg_impl`, `dec_del`, `reg_financ`; pubid#755); on an older runtime
  # every implementing and delegated act is a crawl error.
  # 2.0.46 also types the ITU-R Resolution (`Resolution ITU-R 1-9`,
  # `pubid:itu:resolution`, relaton#402) that `Relaton::Itu::DataParserR`
  # writes; an older runtime cannot parse it, so the relaton-data-itu crawl
  # would leave every Resolution out of the index.
  # 2.0.49 types the Wmo flavor (the four series heads + the widening
  # round, pubid#763) and 2.0.50 the dotted publication versions
  # (Adobe Publication pdf-reference-1.7, tiff-6.0 - pubid#770): the
  # Adobe flavor's canonical spellings do not parse on an older runtime,
  # so the dataset's versioned records stay unfindable.
  # 2.0.52 types the IHO S-158 checks_for model (number=158,
  # checks_for=NNN - relaton#612) and the adopted IHO MRN guidance URNs
  # (urn:mrn:iho:pub:spec:...); 2.0.55 renames the member facet to the
  # generic wire key product (relaton#619): the rebuilt relaton-data-iho
  # index rows deserialize only on a runtime carrying the current model,
  # so an older one rejects the whole index.
  # 2.0.64 carries the EVS designation set (pubid#822/#823, grammar 0.4.0):
  # the direct international adoptions (`EVS-ISO 28000:2022+A1:2024`), the
  # joint `EVS-ISO/IEC …` designation, the CEN/CLC adoptions and the
  # consolidated `+A1` forms. On an older runtime those two citations raise
  # Pubid::Errors::ParseError, so the EVS processor cannot even query the
  # catalogue for them (relaton#655).
  # 2.0.121 carries the ASTM/AAMI/ASME residual folds and the re-baked
  # astm/aami artifacts from pubid-grammar#228 (relaton-data-astm#1,
  # relaton-data-aami#1, relaton-data-asme#1): the ASTM R-series face
  # (`ASTM R0028`), the AAMI " and " amendment separator, and the preparse
  # folds `Relaton::Astm::Designation.from_doi` mirrors. The relaton-data-astm
  # /aami index rows carry the decoded printed designations and the R-series,
  # which an older pubid cannot parse (pubid#1017).
  spec.add_dependency "pubid", "~> 2.0", ">= 2.0.121"

  # JSON parse/generate across the flavor fetchers, the index and the db:
  # yeptris's strict RFC 8259 surface replaces the stdlib json gem's calls.
  # The boundary parser needs the allow_duplicate_key: opt-out, which
  # 0.6.51.0 carries (yeptris-ruby#339, published 2026-10-30).
  spec.add_dependency "yeptris", "~> 0.6.51"
  spec.add_dependency "rfcxml", "~> 0.4.3"
  spec.add_dependency "rubyzip", "~> 3.7"
  # 0.3.3 is the floor, not a preference: it sets an identifying User-Agent
  # (a bare Faraday one trips Cloudflare's bot heuristics on api.w3.org) and
  # makes its 403 retry actually fire. See docs/w3c.md.
  spec.add_dependency "w3c_api", "~> 0.3.3"

  spec.metadata["rubygems_mfa_required"] = "true"
end
