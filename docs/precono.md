# precono — diagnostics and channels (architecture notes)

Relaton is the first Precono emitter (relaton#978, metanorma#2078). Warnings
and errors are **data** — `Precono::Diagnostic` values reachable through the
API — and operational telemetry goes through **declared channels**
(`Precono::Channel` / `Precono::LogEvent`). Library code never prints: the
per-Ractor collector records diagnostics, and a sink (by default the existing
Relaton logger pool) forwards them.

## Profile

`Relaton::Profile::FRAGMENT` is the frozen, Ractor-shareable profile fragment
(`lib/relaton/profile.rb`), kept identical to
`precono-schema/profiles/relaton.json` (schema repo). It targets Precono
schema 0.2 (`profile_version` `0.2.0`):

- `source`: `relaton`; `code_prefixes`: `RELATON_`.
- codes: `RELATON_PUBID` (an identifier content could not be parsed as its
  flavor's Pubid), `RELATON_GB_ISOICS` (a GB CCS code has no entry in the ISO
  ICS list).
- extension: `relaton.flavor` (string) carried in `metadata`; its JSON-LD
  context fragment maps it to `https://precono.org/ns/relaton#flavor`.
- channels: `relaton.parse`, `relaton.fetch`, `relaton.scrape`.

Provider API: `Relaton.precono_profile`, `Relaton.precono_channels`
(and its alias `Relaton.log_channels`). `Precono.validate_profile` and
`Precono.validate_with_registry` guard the fragment in
`spec/relaton/precono_spec.rb`.

## Diagnostics

`Relaton::Diagnostics` (`lib/relaton/diagnostics.rb`) owns the per-Ractor
collector (`Relaton::Context` slot) and the configured sink:

```ruby
Relaton::Diagnostics.collect { Relaton::Gb::CCS.new(code: "L80") }
# => [#<data Precono::Diagnostic code="RELATON_GB_ISOICS", ...>]

Relaton::Diagnostics.diagnostics  # what this Ractor recorded
Relaton::Diagnostics.drain        # ... and clear
Relaton::Diagnostics.emit(code:, severity:, message:, metadata:)
Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink  # silence
```

`emit` passes `location:` through: it takes a schema 0.2 `Precono::Location`
(the abstract locator — `artifact`, `range`, `pointer`/`pointer_scheme`,
`symbol`, `context`) or its hash form. No relaton diagnostic emits a location
today (relaton#981).

`spec/relaton/precono_spec.rb` asserts the values are frozen and
`Ractor.shareable?`; each Ractor has its own collector and Context.

`Diagnostics::LegacySink` is the default sink: it writes the message through
`Relaton.logger_pool` at the mapped level with the flavor's legacy progname
(`relaton-iso`, …), so the warnings migrated from `Util.warn` print exactly
as before. `Diagnostics::NullSink` discards them.

Migrated sites:

- the four `Failed to parse Pubid: …` warnings in the ISO, IEC, NIST and
  CCSDS `Docidentifier` classes become `RELATON_PUBID` (`metadata` carries
  `relaton.flavor`);
- `Relaton::Gb::CCS` no longer lets `isoics` print
  `[isoics] code "…" not found in ICS list` for a GB CCS code: the inherited
  `Bib::ICS#populate_text_from_isoics` lookup is guarded by
  `Bib::ICS.isoics_listed?` (the `Isoics::Data::TABLE` check) and a missing
  entry is recorded as `RELATON_GB_ISOICS`.

## Channels

`Relaton::Log` (`lib/relaton/log.rb`) is the channel provider. The declared
channels are frozen `Precono::Channel` values (`Relaton.precono_channels`);
a host enumerates and configures them per Ractor:

```ruby
Relaton::Log.configure do |config|
  config.channel("relaton.parse").level = "debug"
  config.channel("relaton.parse").sink = MySink.new       # responds to #write
end

logger = Relaton::Log.channel("relaton.parse")           # per-Ractor logger
logger.info("parsed", attributes: { "relaton.flavor" => "iso" })
# => #<data Precono::LogEvent channel="relaton.parse" ...>
```

The default sink is `Relaton::Log::NullHandler` (silent, stateless,
shareable); `Relaton::Log::LoggerSink` forwards events to the existing
`Relaton.logger_pool`. A `ChannelLogger` filters below its configured level
and builds `Precono::LogEvent` values. A logger is never shared between
Ractors: each Ractor materialises its own from the frozen channel
declarations and its own Context-owned configuration
(`Relaton::Log.reset_configuration!` is the spec seam).

## Ractor notes

- `Profile::FRAGMENT`, `Profile::CHANNELS`, `Diagnostics::LegacySink::LEVELS`,
  `Log::ChannelLogger::LEVEL_INDEX` and `Log::LoggerSink::LEVELS` are
  load-time, deep-frozen (`Relaton::Shareable`) tier-1 constants.
- The collector and channel configuration are tier-2 Context slots
  (`:relaton_diagnostics_collector`, `:relaton_diagnostics_sink`,
  `:relaton_log_configuration`), rebuilt per Ractor.
- `ChannelLogger`'s level methods are explicit `def`s, not `define_method`
  blocks: a block-backed method is an un-shareable Proc and a worker Ractor
  calling it raises.
- `Relaton.prepare!` loads `Profile`, `Diagnostics` and `Log` with the other
  `SHARED_COMPONENTS`.
