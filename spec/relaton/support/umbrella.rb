# frozen_string_literal: true

# Umbrella (Relaton::Db) suite setup — auto-loaded by the shared spec_helper
# only when CWD is spec/relaton/. Moved here from the former per-suite
# spec_helper so all suites can share one helper.

require "fileutils"
require "vcr"

VCR.configure do |c|
  c.cassette_library_dir = "vcr_cassettes" # (sic) matches this suite's cassette dir
  c.default_cassette_options = {
    clean_outdated_http_interactions: true,
    re_record_interval: nil, # deliberate re-record only; auto-rerecord made CI hit unreachable live hosts
    record: :once,
    allow_playback_repeats: true,
    preserve_exact_body_bytes: true,
  }
  c.hook_into :webmock
  c.configure_rspec_metadata!
  # A local TCP server in the connection-reuse specs (relaton#1010) is not
  # an HTTP interaction to record or block.
  c.ignore_localhost = true
end

require "relaton/db"

# The registry loads flavors lazily in production (see lazy_loading_spec.rb): it
# requires only each flavor's processor file, not its heavy top-level. But
# umbrella specs reference flavor constants directly (Relaton::Iso::ItemData,
# Relaton::Nist::Bibliography, ...), so eager-load every flavor here to keep the
# suite order-independent. Test process only; production stays lazy.
Relaton::Db::Registry::SUPPORTED_GEMS.each do |b|
  require b
rescue LoadError
  # flavor gem not present in this environment — skip it
end

# A spec that resets the configuration reads the environment again, so a
# developer's RELATON_USE_API / RELATON_API_HOST would send it to the API.
# The API tier is on by default (relaton#843); the suite keeps it off.
ENV.delete "RELATON_API_HOST"
ENV["RELATON_USE_API"] = "0"
Relaton::Db.configure do |config|
  config.use_api = false
end

# `Relaton::Db` hands a flavor's `get` the parsed pubid (relaton#205), not the
# reference String. The matcher takes the pubid's printed form, which can be a
# normalized form of the reference (`NIST SP 800-38A Add` prints with a
# trailing `.`). It does not compute the expectation with `Db`'s own code, so
# it can fail. As an argument matcher:
#   expect(Relaton::Iso::Bibliography).to receive(:get)
#     .with(pubid_of("ISO 19115-1"), nil, {})
RSpec::Matchers.define :pubid_of do |printed|
  match do |actual|
    actual.is_a?(Pubid::Identifier) && actual.to_s == printed
  end
  description { "a pubid that prints #{printed.inspect}" }
end
