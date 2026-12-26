# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# The rawbib fixture expectations reconcile against pubid 2.0.0.pre.alpha.28
# (the stage-word faces: "-YYYY-MM" dates, the D= designator, the glued
# "/V<n>" iteration, pubid#203 — plus the draft-preservation and render
# fixes the ieee IdamsParser fixtures require). alpha.30 additionally
# carries the Pubid::Evs identifiers the relaton/evs flavor parses, the
# evs/cen ETSI and TS faces, the IEEE REV/draft-date identity, and since
# alpha.31 the corrigendum-draft reorder with glued -yyyy-mm dates
# (pubid#529-#532) and the joint IEEE/CSA draft-date glue (#533/#534).
# The gemspec floor follows.
# alpha.32 casts the NIST from_hash number through the number component
# deterministically (pubid#540), and alpha.34 classifies the OMG glued
# catalogue beta label into the version (pubid#548). The raw-Hash dump of
# relaton#272 is gone; the nist suite passes standalone. alpha.35 sheds
# the dotted draft designator's zero padding (pubid#552, the
# 2026-10-19 ruling: "D013.0" -> "D13.0") and rides the stage iteration
# onto the D= face. alpha.36-38 close the track-01 reference-lossiness
# wave: the NIST "Suppl" spelling and the supplement revision fold
# (pubid#553), the IEEE D= designator re-parses in every rendered form
# (pubid#556), and the IEEE-led joint dash/underscore stage aliases
# re-spell as their D= face (pubid#559). alpha.39 re-spells the
# remaining catalogue aliases (pubid#560): the stage-first joint dash
# part with a bare comma year, the glued WD tail, the glued language
# marker, the two-digit draft ordinal and the revision word after the
# draft. The rawbib fixtures for the WD tail and the 11073 draft move
# to the faces this release renders. alpha.40 resolves the draft-stage
# ladder on project-draft aliases (pubid#561): a date-only "Draft Std"
# takes the fabricated D1 stage, and a stage-token draft version
# ("/DCD1") takes that stage. No rawbib expectation moves. alpha.41
# rebuilds the NIST URN payload's part letter, edition additional text
# and addendum markers (pubid#562) — URN ingestion only; no rawbib
# expectation moves. alpha.42 adds the missing revision_of? relational
# predicate and makes dated_version_of?/draft_of? compare exclude lists
# instead of matches?, so they stop raising on NIST's wildcard matches?
# (pubid#563). API addition only; no rawbib expectation moves. alpha.43
# drops the last two require_relative calls in library code (pubid#565,
# autoload only); no rawbib expectation moves. alpha.44 gates every
# shipped PARG artifact on its freshness envelope (pubid#566, spec only);
# no rawbib expectation moves. alpha.45 adds the full-corpus throughput
# benchmark and its release wiring (pubid#567, dev tooling only); no
# rawbib expectation moves. alpha.46 repairs the ISO URN rebuild's
# supplement-family stages and bare languages (pubid#569) — parse_urn
# only; no rawbib expectation moves. alpha.47 makes the ISO
# harmonized-code stage lookup deterministic (pubid#570) — parse_urn
# only; no rawbib expectation moves. alpha.48 is input-side only: the
# IEC stage-alias registrations (ADIS/AWI/DIS/CDISH/CDPAS) with the
# stage-code SSOT extract (pubid#571) and the JCGM dotted supplement
# tolerance (pubid#574, "Amd.1:2026" in, "Amd 1" rendered unchanged) —
# locate_stage lookups and an alternate input form; no rawbib
# expectation moves. alpha.49 completes the IEC stage-code SSOT round
# (pubid#578, registry lookups only). alpha.50 carries YARD docs
# (pubid#579), the NIST index-suffix normalization to its long form
# (pubid#584), the NIST n+UPPER annex-suffix parse (pubid#585) and the
# bare ISO TC reference parse (pubid#583); alpha.51 stops the NIST
# number suffix from consuming the annex token (pubid#586); alpha.52
# wires the ISO RFC 5141-bis additive extension through from_urn onto
# the one URN render path (pubid#587). The NIST suffix pair and the
# ISO URN path are parse/render-side: no rawbib expectation moves, but
# the corpus known_failures reconciliation rides this bump.
# alpha.53-57 close the two-party draft-face wave: the ISO guide-chain
# URN supplement resolution and the docnumber guard (pubid#591), the #582
# D= draft-stage lookup plus the two-party joint routing (pubid#593), the
# printed-joint strip, and the draft-face round-trip convergence
# (pubid#595): the draft reader stores the compact wire form and
# from_hash materializes the runtime components, so rebuilt IEEE rows
# compare equal to their parses.
# alpha.58-59 carry the draft wire-form convergence and the joint /D
# ruling (pubid#598/#602): a joint row carrying a numeric /D designator
# is a draft, and its face carries the word Draft alongside the P
# (pubid#597). The two P24774 rawbib pins move onto the Draft faces.
# alpha.60-62 converge the Draft component and add wrapped_edition_of?
# to the relational vocabulary (pubid#601/#606, pubid#580's ruling): a
# dated base query resolves the wrapped record of that edition. No
# rawbib expectation moves; the retrieval fixture's wrapper case flips.
# pubid 2.0.4 floors the IHO series identity components (year/volume/issue,
# pubid#635/#637) the relaton-data-iho re-key (relaton#407) keys records on;
# a runtime older than the release rejects the components it does not implement.
# pubid 2.0.9 carries the SAE Crossref codes (pubid#665) the SAE index keys on.
# pubid 2.0.21 parses the PLATEAU Handbook volume label (本編 / 本編＋付録).
# It also reads the SDOs' printed spellings: NIST "FIPS PUB <n>" and the ECMA
# "Edition 5.1" faces (pubid#697, #698; metanorma-pdfa#114).
# pubid 2.0.44 carries Pubid::Arxiv (pubid#753), the arXiv flavor's key (relaton#42),
# and Pubid::Eu (pubid#752), the EU flavor's key (relaton#44); 2.0.46 parses
# the EU ELI subtypes (`reg_impl`, …; pubid#755).
# pubid 2.0.46 types the ITU-R Resolution (pubid:itu:resolution, relaton#402).
# pubid 2.0.50 carries the Adobe dotted version face (pubid#770: `Adobe
# Publication pdf-reference-1.7`, `tiff-6.0`, `xfa-3.3`); the
# relaton-data-adobe index keys 12 rows on it.
# pubid 2.0.64 carries the EVS designation set (pubid#822/#823, grammar
# 0.4.0): the direct international adoptions (EVS-ISO/IEC), the joint
# EVS-ISO/IEC designation, the CEN/CLC adoptions and the +A1 consolidated
# forms, which the EVS processor's fetch routes on (relaton#655).
# pubid#838 (merge 54ff8773) prints the IEEE draft of a joint id with an
# ISO stage; pubid#856 (merge ef905a21) rounds the external stage on the
# joint draft so the ISO face prints the colon year (`ISO/IEC/IEEE FDIS
# P15288/D3:2007`) and both faces round-trip; no release carries them yet.
gem "pubid", "~> 2.0.90" # 2.0.90: Ractor-safe (pubid#888, relaton#886) and the first release with Pubid::Nema (pubid#863/#867) and Pubid::Bsh (pubid#859); was git ref b76004681dbf3419c84edc5d6981bd4741251da1, adds Pubid::Nema (pubid#863/#867); was 0259ce6e0695f321bed80bc7661e5fc2ff39afcb, adds Pubid::Bsh (pubid#859); was ef905a218726260819d7cb9752bcc12eb5780c04, 2.0.71-era: the IEEE joint-draft external-stage round trip (pubid#856); was 230367373, 2.0.71: the NIST month+year edition drops its empty id (pubid#843; the last Law 1b entry); was f45c9e64, 2.0.70: the ISO directives-supplement publisher round-trips as its own class (pubid#842; Law 1b exposure); was 09b32af7, 2.0.69: the CIE undated prints the corpus fuzz renders (pubid#840: /E, x-series + /slug, joint IEC without part or year); was 54ff8773 (2.0.67-era, the IEEE joint-draft render), before it "~> 2.0.66", before it "~> 2.0.64", before it "~> 2.0.55", before it "~> 2.0.46", then a git ref at the dotted-versions fix: 2.0.49 types the Wmo flavor (pubid#763), 2.0.50 the dotted publication versions (pubid#770); earlier: the WES (E)/TR/TS parse (pubid#716), after the 2.0.24 no-sector ITU OB face (pubid#696); a cached 2.0.24 must not satisfy
# lutaml 0.12.39 is the first release carrying lutaml#1797: the implicit
# empty-collection default is dropped from the Ractor metadata snapshot and
# rebuilt per Ractor — without it a non-main Ractor reconstructs no attribute
# descriptors and a generated setter crashes with `cast_value for nil` (the
# pubid parse). It predates lutaml#1860 (Ruby 4.1 forbids a worker Ractor's
# class_eval on a main-created class — lutaml#1853), so the pin rode main
# at 5e4b72a7 until a release carried it: 0.12.48 does (the tag is 57
# commits past that ref), and 0.12.51 is the first release whose Ruby 4.1
# platform gems were cross-built on the rake-compiler-dock 1.13.0 (4.1.0
# final). The pin also broke the dependent-gem legs of gems that floor
# lutaml at 0.12.48 (pubid#931): a git ref reports the version its version.rb
# carries (0.12.39), which no floor above it can resolve (pubid#943).
gem "lutaml", "~> 0.12.51"

# parsanol 1.3.114 (ruby#361) carries the numeric capture editions —
# the canonical edition 2 header and the integer envelope field — and
# the edition-2 whitespace-class glue fix; pubid rides it
# (pubid#617 re-bakes every artifact at 1.3.114 and floors the gemspec
# there), so the pin moves with it.

# lutaml-model 0.8.163 (2026-11-04) dropped non-default attributes from
# to_hash: Pubid::Ietf's `version` no longer serialized, so
# "draft-ietf-quic-transport-34" round-tripped as "draft-ietf-quic-transport".
# The floor now governs (gemspec `~> 0.8.164`, fleet convention: pessimistic
# floor at the latest patch); 0.8.164 carries the hash-verbatim fix
# (lutaml-model#1121) — relaton's IETF pubid contract spec is the judge.
# (History: 0.8.160-0.8.162 serialized `version` correctly; the temporary
# "< 0.8.163" cap is superseded by this floor.)


# Default group (installed even when the release strips dev/test): the release
# job runs `bundle config without 'development test'` before `bundle exec rake
# build_all`, so rake must live outside those groups or publishing can't run it.
gem "rake"

group :development, :test do
  # XML/YAML canonical comparison matchers for specs. The former
  # "< 0.3.52" pin is lifted: on the current line (canon 0.3.122 /
  # leptris 1.9.401 / yeptris 0.6.56.1) requiring canon no longer loads
  # yeptris, `Object#to_yaml` stays owned by Object, and the `---`
  # header round-trips. Verified 2026-11-03.
  gem "canon", "~> 0.3.122"
  # The relaton-render corpus specs exercise the shared ISO 690 test suite.
  gem "iso-690-test-suite", github: "relaton/iso-690-test-suite"
  gem "pry"            # bin/console
  gem "rspec"
  gem "rspec-command"  # relaton-cli acceptance specs
  gem "rspec-html"     # relaton-cli
  gem "moxml", ">= 0.5.113" # lutaml/moxml#336: the formattedref add_child TypeError fixed in 0.5.113 (relaton#254)
gem "simplecov"
  gem "timecop"
  gem "vcr"
  gem "webmock"
  gem "webrick"
end
# leptris ~> 1.9.401: the line canon 0.3.122 requires; its
# yeptris 0.6.56.1 companion no longer replaces Object#to_yaml on
# require (verified 2026-11-03: Object keeps ownership, the `---`
# header round-trips), which is what made the canon "< 0.3.52" pin
# unnecessary. Keeps the preceding notes: the 1.9.386/398 line carried
# the Ruby 4.0 memory-allocation fix (leptris#1755) and the moxml 0.5.174
# binding floor.
# 0.6.66.0 (2026-11-14 16:58, between CI's green and red runs) shipped a
# records-lane materializer regression - parse dropped a quoted source
# entry, appended a stray character to a <sup>-adjacent title, and
# scan_by_tag crashed on nil (bipm data_outcomes_parser, all six legs);
# relaton rode 0.6.65 until 0.6.66.1 (2026-11-15) carried the fix.
# Validated 2026-11-15: bipm 289/0, sae 57/0, bib 514/0 on 0.6.66.1.
gem "yeptris", "~> 0.6.66"
gem "leptris", "~> 1.10.1"
