# frozen_string_literal: true

require "relaton/w3c/data_fetcher"

RSpec.describe Relaton::W3c::DataFetcher do
  it "create output dir and run fetcher" do
    expect(FileUtils).to receive(:mkdir_p).with("dir")
    fetcher = double("fetcher")
    expect(fetcher).to receive(:fetch).with(nil)
    expect(described_class).to receive(:new).with("dir", "xml").and_return(fetcher)
    allow(fetcher).to receive(:digest_ledger=)
    described_class.fetch output: "dir", format: "xml"
  end

  describe ".fetch_versions?" do
    around do |ex|
      orig = ENV["RELATON_W3C_FETCH_VERSIONS"]
      ex.run
      ENV["RELATON_W3C_FETCH_VERSIONS"] = orig
    end

    it "defaults to true when unset" do
      ENV.delete("RELATON_W3C_FETCH_VERSIONS")
      expect(described_class.fetch_versions?).to be true
    end

    it "is false for falsey values" do
      %w[false 0 no off FALSE Off].each do |v|
        ENV["RELATON_W3C_FETCH_VERSIONS"] = v
        expect(described_class.fetch_versions?).to be(false), "expected #{v.inspect} to disable"
      end
    end

    it "is true for any other value" do
      ENV["RELATON_W3C_FETCH_VERSIONS"] = "true"
      expect(described_class.fetch_versions?).to be true
    end
  end

  context "instance" do
    subject { described_class.new("dir", "bibxml") }
    let(:index) { double("index") }

    before do
      allow(Relaton::Index).to receive(:find_or_create)
        .with(:W3C, file: "index-v2.yaml",
                    pubid_class: ::Pubid::W3c::Identifier).and_return(index)
    end

    it "initialize fetcher" do
      expect(subject.instance_variable_get(:@ext)).to eq "xml"
      expect(subject.instance_variable_get(:@output)).to eq "dir"
      expect(subject.instance_variable_get(:@format)).to eq "bibxml"
      expect(subject).to be_instance_of(described_class)
    end

    context "#fetch" do
      let(:spec_link) { double("spec_link") }
      let(:spec_links) { double("spec_links", specifications: [spec_link]) }
      let(:specs) { double("specs", links: spec_links, pages: 1) }

      before do
        allow(index).to receive(:save)
      end

      # A one-page crawl that queues nothing interesting — the shared setup for
      # the completeness guards below, which care about what happens after the
      # worker pool drains rather than about pagination.
      def single_page_client
        allow(specs).to receive_messages(page: 1, pages: 1)
        allow(specs).to receive(:next?).and_return(false)
        client = double("client")
        allow(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(subject).to receive_messages(client: client, fetch_spec: nil)
        client
      end

      # Losses have to be produced from inside the crawl: #fetch resets the
      # bookkeeping on entry, so anything seeded beforehand is wiped.
      def throttle_losses(count)
        allow(subject).to receive(:fetch_spec) do
          count.times { |i| Relaton::W3c::SafeRealize.throttled["https://example.com/#{i}"] = true }
        end
      end

      it "iterates through paginated specifications by page number" do
        specs2_links = double("specs2_links", specifications: [spec_link])
        specs2 = double("specs2", links: specs2_links, page: 2)

        allow(specs).to receive_messages(page: 1, pages: 2)
        expect(specs).to receive(:next?).and_return(true)
        expect(specs2).to receive(:next?).and_return(false)

        client = double("client")
        # Page 1 fetched with embed, page 2 fetched via page-number param —
        # both through the client so embedded_data is populated each time.
        allow(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(client).to receive(:specifications).with(embed: true, page: 2).and_return(specs2)
        allow(subject).to receive(:client).and_return(client)
        allow(subject).to receive(:fetch_spec)

        subject.fetch

        expect(client).to have_received(:specifications).with(embed: true, page: 2)
      end

      it "fetches the index with embed and hands the page to fetch_spec" do
        allow(specs).to receive(:page).and_return(1)
        expect(specs).to receive(:next?).and_return(false)
        client = double("client")
        expect(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(subject).to receive(:client).and_return(client)
        expect(subject).to receive(:fetch_spec).with(spec_link, specs)
        subject.fetch
      end

      it "stops crawling when interrupted but still saves the index" do
        subject.instance_variable_set(:@interrupted, true)
        client = double("client")
        allow(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(subject).to receive(:client).and_return(client)

        # No spec is processed, but progress collected so far is still saved.
        expect(subject).not_to receive(:fetch_spec)
        expect(index).to receive(:save)

        expect { subject.fetch }
          .to output(/interrupted/i).to_stderr_from_any_process
      end

      it "restores the previous SIGINT handler after the crawl" do
        sentinel = ->(_sig) {}
        previous = Signal.trap("INT", sentinel)
        begin
          allow(specs).to receive(:page).and_return(1)
          allow(specs).to receive(:next?).and_return(false)
          client = double("client", specifications: specs)
          allow(subject).to receive(:client).and_return(client)
          allow(subject).to receive(:fetch_spec)

          subject.fetch

          expect(Signal.trap("INT", "DEFAULT")).to eq sentinel
        ensure
          Signal.trap("INT", previous || "DEFAULT")
        end
      end

      it "aborts without saving when a page fetch fails mid-pagination" do
        allow(specs).to receive_messages(page: 1, pages: 3)
        allow(specs).to receive(:next?).and_return(true)

        client = double("client")
        allow(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(client).to receive(:specifications).with(embed: true, page: 2)
          .and_raise(Lutaml::Hal::Error.new("rate limited"))
        allow(subject).to receive(:client).and_return(client)
        allow(subject).to receive(:fetch_spec)
        allow(subject).to receive(:sleep) # don't actually back off in the test

        # A failed page fetch must not be mistaken for end-of-list: the crawl
        # aborts and the (truncated) index is never saved.
        expect(index).not_to receive(:save)
        expect { subject.fetch }
          .to raise_error(described_class::CrawlIncompleteError, /page 1/)
      end

      it "aborts when pagination ends before the last advertised page" do
        allow(specs).to receive_messages(page: 1, pages: 3)
        allow(specs).to receive(:next?).and_return(false)

        client = double("client")
        allow(client).to receive(:specifications).with(embed: true, page: 1).and_return(specs)
        allow(subject).to receive(:client).and_return(client)
        allow(subject).to receive(:fetch_spec)

        expect(index).not_to receive(:save)
        expect { subject.fetch }
          .to raise_error(described_class::CrawlIncompleteError, /page 1 of 3/)
      end

      context "when the first page is rate-limited" do
        let(:governor) { Relaton::W3c::SafeRealize.governor }
        let(:client) { double("client") }

        before do
          allow(specs).to receive_messages(page: 1, pages: 1)
          allow(specs).to receive(:next?).and_return(false)
          allow(subject).to receive_messages(client: client, fetch_spec: nil)
          allow(governor).to receive(:wait).and_return(0.0)
        end

        it "waits on the governor and continues the crawl" do
          calls = 0
          allow(client).to receive(:specifications).with(embed: true, page: 1) do
            calls += 1
            raise Lutaml::Hal::TooManyRequestsError, "Status: 429" if calls == 1

            specs
          end
          allow(governor).to receive(:throttled!).and_return(false)

          expect(index).to receive(:save)
          subject.fetch
          expect(governor).to have_received(:throttled!).once
          expect(subject).to have_received(:fetch_spec).with(spec_link, specs)
        end

        it "ends with the governor's give-up when every answer is a 429" do
          allow(client).to receive(:specifications).with(embed: true, page: 1)
            .and_raise(Lutaml::Hal::TooManyRequestsError.new("Status: 429"))
          rounds = 0
          allow(governor).to receive(:throttled!) { (rounds += 1) >= 3 }
          allow(governor).to receive(:exhausted?) { rounds >= 3 }

          expect(index).not_to receive(:save)
          expect { subject.fetch }
            .to raise_error(described_class::CrawlIncompleteError, /rate-limited/)
        end
      end

      it "aborts when the first page fails on every attempt" do
        client = double("client")
        allow(client).to receive(:specifications).with(embed: true, page: 1)
          .and_raise(Lutaml::Hal::Error.new("Status: 500"))
        allow(subject).to receive_messages(client: client, fetch_spec: nil)
        allow(subject).to receive(:sleep)

        expect(index).not_to receive(:save)
        expect { subject.fetch }.to raise_error(
          described_class::CrawlIncompleteError, /failed to fetch specifications page 1/
        )
      end

      # The Aug-2026 crawl permanently dropped 1,412 rate-limited resources and
      # would have committed that hollowed-out dataset had page 13 happened to
      # succeed. crawler.rb wipes data/ before every run, so such a commit is a
      # mass deletion — the completeness guard has to cover per-resource loss,
      # not just pagination.
      context "when resources were lost to rate limiting" do
        before { single_page_client }

        it "aborts without saving once the throttle budget is blown" do
          throttle_losses described_class.max_throttled_losses + 1

          expect(index).not_to receive(:save)
          expect { subject.fetch }
            .to raise_error(described_class::CrawlIncompleteError, /rate limiting/)
        end

        it "still saves when the losses stay within budget" do
          throttle_losses described_class.max_throttled_losses

          expect(index).to receive(:save)
          expect { subject.fetch }.not_to raise_error
        end

        it "still saves a deliberately interrupted crawl" do
          # Ctrl-C already means "give me what you have"; the budget must not
          # turn that documented behaviour into a hard failure.
          subject.instance_variable_set(:@interrupted, true)
          throttle_losses described_class.max_throttled_losses + 1

          expect(index).to receive(:save)
          expect { subject.fetch }.not_to raise_error
        end
      end

      it "aborts without saving once the governor gives up on the limiter" do
        single_page_client
        allow(Relaton::W3c::SafeRealize.governor).to receive(:exhausted?).and_return(true)

        expect(index).not_to receive(:save)
        expect { subject.fetch }
          .to raise_error(described_class::CrawlIncompleteError, /rate-limited/)
      end

      # The message must name the threshold that was actually crossed.
      # #throttle_rounds is the LIVE counter and #succeeded! resets it, so a
      # straggler success after the latch made the Aug-2026 log claim the
      # crawl "gave up after 2 consecutive backoffs" when GIVE_UP_AFTER is 5.
      it "names the round count as it stood when the give-up latched" do
        single_page_client
        governor = Relaton::W3c::SafeRealize.governor
        allow(governor).to receive_messages(
          exhausted?: true, give_up_rounds: 5, throttle_rounds: 2, throttle_count: 123
        )

        expect { subject.fetch }.to raise_error(
          described_class::CrawlIncompleteError,
          /gave up after 5 consecutive backoffs \(123 rate-limited responses,/,
        )
      end

      # The request rate the host saw is the first thing to check after a ban.
      it "names the paced request count and the gap in the abort message" do
        single_page_client
        allow(Relaton::W3c::SafeRealize.governor).to receive(:exhausted?).and_return(true)
        allow(Relaton::W3c::SafeRealize.pacer).to receive_messages(requests: 4321, gap: 0.12)

        expect { subject.fetch }.to raise_error(
          described_class::CrawlIncompleteError, /4321 requests paced at a 0\.12 s gap/
        )
      end

      it "stops paginating as soon as the governor gives up" do
        allow(specs).to receive_messages(page: 1, pages: 9)
        allow(specs).to receive(:next?).and_return(true)
        client = double("client")
        allow(client).to receive(:specifications).and_return(specs)
        allow(subject).to receive_messages(client: client, fetch_spec: nil)
        allow(Relaton::W3c::SafeRealize.governor).to receive(:exhausted?).and_return(true)

        expect { subject.fetch }.to raise_error(described_class::CrawlIncompleteError)
        # Never asked for page 2: giving up beats grinding on for hours.
        expect(client).not_to have_received(:specifications).with(embed: true, page: 2)
      end

      # Without it lutaml-hal's DEFAULT_MAX_RETRY_AFTER (300 s) applies, so a
      # large Retry-After on a 429 can park one thread inside the HTTP layer
      # for up to 5 x 300 s with the governor hearing nothing — exactly what
      # the compressed chain exists to prevent. The hint is not discarded:
      # Governor.retry_after reads it off the same error and floors the
      # pool-wide cooldown with it.
      it "caps a server-instructed wait to the compressed chain" do
        expect(described_class::UPSTREAM_RATE_LIMITING[:max_retry_after])
          .to eq described_class::UPSTREAM_RATE_LIMITING[:max_delay]
      end

      it "shortens w3c_api's own retries so the governor sees a 429 promptly" do
        single_page_client
        hal = double("hal", connection: Faraday.new)
        allow(W3cApi::Hal).to receive(:instance).and_return(hal)
        expect(hal).to receive(:configure_rate_limiting)
          .with(described_class::UPSTREAM_RATE_LIMITING)
        # w3c_api >= 0.3.3 rebuilds the register itself. Calling reset_register
        # on top would leave it unregistered in lutaml-hal's GlobalRegister,
        # where Link#realize raises on a missing name.
        expect(hal).not_to receive(:reset_register)

        subject.fetch
      end

      it "keeps 5xx on its full retry allowance" do
        # lutaml-hal shares one max_retries between 429 and 5xx, and a 5xx is
        # still a permanent skip — shortening it would blacklist a burst of
        # resources on a wobble the old policy rode out, invisibly (skipped
        # resources are not counted by the throttle budget).
        expect(described_class::UPSTREAM_RATE_LIMITING[:max_retries]).to eq 5
      end

      it "survives a w3c_api that no longer exposes the rate-limit setter" do
        single_page_client
        hal = double("hal", connection: Faraday.new)
        allow(W3cApi::Hal).to receive(:instance).and_return(hal)

        expect { subject.fetch }.not_to raise_error
      end

      it "resets the throttle bookkeeping so a re-run starts clean" do
        single_page_client
        Relaton::W3c::SafeRealize.throttled["stale"] = true

        subject.fetch

        expect(Relaton::W3c::SafeRealize.throttled).to be_empty
      end
    end

    context "#fetch_specifications_page" do
      let(:client) { double("client") }
      let(:page) { double("page") }

      before do
        allow(subject).to receive(:client).and_return(client)
        allow(subject).to receive(:sleep) # keep backoff instant in tests
      end

      it "retries a transient failure and returns the page on success" do
        calls = 0
        allow(client).to receive(:specifications).with(embed: true, page: 2) do
          calls += 1
          raise Lutaml::Hal::Error, "rate limited" if calls < 2

          page
        end

        expect(subject.send(:fetch_specifications_page, 2)).to eq page
        expect(calls).to eq 2
      end

      it "returns nil after exhausting retries" do
        allow(client).to receive(:specifications).with(embed: true, page: 2)
          .and_raise(Lutaml::Hal::Error.new("rate limited"))

        expect(subject.send(:fetch_specifications_page, 2)).to be_nil
        expect(client).to have_received(:specifications)
          .with(embed: true, page: 2).exactly(described_class::PAGE_FETCH_ATTEMPTS).times
        expect(subject).to have_received(:sleep).exactly(described_class::PAGE_FETCH_ATTEMPTS - 1).times
      end

      context "when the page is rate-limited" do
        let(:governor) { Relaton::W3c::SafeRealize.governor }

        before do
          allow(client).to receive(:specifications).with(embed: true, page: 2)
            .and_raise(Lutaml::Hal::TooManyRequestsError.new("Status: 429"))
          allow(governor).to receive(:wait).and_return(0.0)
        end

        it "keeps retrying on the shared cooldown until the governor gives up" do
          # PAGE_FETCH_ATTEMPTS must not decide this: giving up after ~3 minutes
          # would pre-empt the escalation ladder and report a pagination fault
          # instead of the real reason. A local sleep is also wrong — it would
          # let the rest of the pool keep hammering the limiter.
          calls = 0
          allow(governor).to receive(:throttled!) { (calls += 1) >= 6 }

          expect(subject.send(:fetch_specifications_page, 2)).to be_nil
          expect(calls).to eq 6
          expect(governor).to have_received(:wait).exactly(6).times
          expect(subject).not_to have_received(:sleep)
        end

        it "does not spend a non-throttle attempt on a 429" do
          allow(governor).to receive(:throttled!).and_return(true)
          expect(subject.send(:fetch_specifications_page, 2)).to be_nil
          expect(client).to have_received(:specifications).with(embed: true, page: 2).once
        end
      end
    end

    context "#fetch_spec" do
      let(:unrealized_spec) { double("unrealized_spec") }
      let(:bib) { double("bib") }
      let(:spec_links) { double("spec_links") }
      let(:spec) { double("spec", links: spec_links) }

      before do
        allow(subject).to receive(:realize).with(unrealized_spec, parent_resource: nil).and_return(spec)
        allow(Relaton::W3c::DataParser).to receive(:parse).with(spec, kind_of(Hash)).and_return(bib)
        allow(subject).to receive(:save_doc)
      end

      it "realizes spec and saves parsed doc" do
        allow(spec_links).to receive(:respond_to?).and_return(false)

        subject.fetch_spec(unrealized_spec)

        expect(subject).to have_received(:realize).with(unrealized_spec, parent_resource: nil)
        expect(Relaton::W3c::DataParser).to have_received(:parse).with(spec, kind_of(Hash))
        expect(subject).to have_received(:save_doc).with(bib).once
      end

      it "realizes the spec from the embedded page when given a parent page" do
        page = double("page")
        allow(subject).to receive(:realize).with(unrealized_spec, parent_resource: page).and_return(spec)
        allow(spec_links).to receive(:respond_to?).and_return(false)

        subject.fetch_spec(unrealized_spec, page)

        expect(subject).to have_received(:realize).with(unrealized_spec, parent_resource: page)
        expect(subject).to have_received(:save_doc).with(bib).once
      end

      # Regression for CI run 33435903404: the latch landed while this spec
      # was in flight, and the fan-out ran to completion anyway. A latched
      # give-up means the run is already lost (guard_rate_limited raises and
      # nothing is saved), so there is nothing to gain by parsing, writing
      # and crawling the versions of one more document.
      it "abandons the spec when the governor latched while it was in flight" do
        allow(Relaton::W3c::SafeRealize.governor).to receive(:exhausted?).and_return(true)
        expect(spec_links).not_to receive(:respond_to?)

        subject.fetch_spec(unrealized_spec)

        expect(Relaton::W3c::DataParser).not_to have_received(:parse)
        expect(subject).not_to have_received(:save_doc)
      end

      it "skips version history when fetch_versions? is false" do
        allow(described_class).to receive(:fetch_versions?).and_return(false)
        # version_history etc. would be consulted only if fetch_versions ran;
        # respond_to? must never be asked when versions are skipped.
        expect(spec_links).not_to receive(:respond_to?)

        subject.fetch_spec(unrealized_spec)

        expect(subject).to have_received(:save_doc).with(bib).once
      end

      it "processes version_history" do
        version1 = double("version1")
        version2 = double("version2")
        realized_version1 = double("realized_version1")
        realized_version2 = double("realized_version2")
        bib_v1 = double("bib_v1")
        bib_v2 = double("bib_v2")
        vh_link = double("vh_link")
        vh_links = double("vh_links", spec_versions: [version1, version2])
        realized_vh = double("realized_vh", links: vh_links)

        allow(spec_links).to receive(:respond_to?).and_return(false)
        allow(spec_links).to receive(:respond_to?).with(:version_history).and_return(true)
        allow(spec_links).to receive(:version_history).and_return(vh_link)
        allow(subject).to receive(:realize).with(vh_link).and_return(realized_vh)
        allow(subject).to receive(:realize).with(version1).and_return(realized_version1)
        allow(subject).to receive(:realize).with(version2).and_return(realized_version2)
        allow(Relaton::W3c::DataParser).to receive(:parse).with(realized_version1).and_return(bib_v1)
        allow(Relaton::W3c::DataParser).to receive(:parse).with(realized_version2).and_return(bib_v2)

        subject.fetch_spec(unrealized_spec)

        expect(subject).to have_received(:save_doc).with(bib)
        expect(subject).to have_received(:save_doc).with(bib_v1)
        expect(subject).to have_received(:save_doc).with(bib_v2)
        expect(subject).to have_received(:save_doc).exactly(3).times
      end

      it "processes predecessor_versions" do
        version = double("version")
        realized_version = double("realized_version")
        bib_v = double("bib_v")
        pv_link = double("pv_link")
        pv_links = double("pv_links", predecessor_versions: [version])
        realized_pv = double("realized_pv", links: pv_links)

        allow(spec_links).to receive(:respond_to?).and_return(false)
        allow(spec_links).to receive(:respond_to?).with(:predecessor_versions).and_return(true)
        allow(spec_links).to receive(:predecessor_versions).and_return(pv_link)
        allow(subject).to receive(:realize).with(pv_link).and_return(realized_pv)
        allow(subject).to receive(:realize).with(version).and_return(realized_version)
        allow(Relaton::W3c::DataParser).to receive(:parse).with(realized_version).and_return(bib_v)

        subject.fetch_spec(unrealized_spec)

        expect(subject).to have_received(:save_doc).with(bib)
        expect(subject).to have_received(:save_doc).with(bib_v)
        expect(subject).to have_received(:save_doc).exactly(2).times
      end

      it "processes successor_versions" do
        version = double("version")
        realized_version = double("realized_version")
        bib_v = double("bib_v")
        sv_link = double("sv_link")
        sv_links = double("sv_links", successor_versions: [version])
        realized_sv = double("realized_sv", links: sv_links)

        allow(spec_links).to receive(:respond_to?).and_return(false)
        allow(spec_links).to receive(:respond_to?).with(:successor_versions).and_return(true)
        allow(spec_links).to receive(:successor_versions).and_return(sv_link)
        allow(subject).to receive(:realize).with(sv_link).and_return(realized_sv)
        allow(subject).to receive(:realize).with(version).and_return(realized_version)
        allow(Relaton::W3c::DataParser).to receive(:parse).with(realized_version).and_return(bib_v)

        subject.fetch_spec(unrealized_spec)

        expect(subject).to have_received(:save_doc).with(bib)
        expect(subject).to have_received(:save_doc).with(bib_v)
        expect(subject).to have_received(:save_doc).exactly(2).times
      end
    end

    context "#save_doc" do
      let(:docid) do
        Relaton::W3c::Docidentifier.new(
          type: "W3C", content: "W3C REC-xml-names", primary: true
        )
      end
      let(:bib) do
        double("bib", docnumber: "W3C REC-xml-names", docidentifier: [docid])
      end

      it "skip on nil" do
        expect(subject).not_to receive(:file_name)
        subject.save_doc nil
      end

      context "new file" do
        before do
          allow(index).to receive(:add_or_update)
        end

        it "bibxml format" do
          expect(bib).to receive(:to_xml).with(no_args).and_return("<xml/>")
          expect(File).to receive(:write)
            .with("dir/rec-xml-names.xml", "<xml/>", encoding: "UTF-8")
          subject.save_doc bib
          expect(index).to have_received(:add_or_update)
            .with(kind_of(::Pubid::W3c::Identifier), "dir/rec-xml-names.xml")
        end

        it "xml format" do
          subject.instance_variable_set(:@format, "xml")
          expect(bib).to receive(:to_xml).with(bibdata: true).and_return("<xml/>")
          expect(File).to receive(:write)
            .with("dir/rec-xml-names.xml", "<xml/>", encoding: "UTF-8")
          subject.save_doc bib
          expect(index).to have_received(:add_or_update)
            .with(kind_of(::Pubid::W3c::Identifier), "dir/rec-xml-names.xml")
        end

        it "yaml format" do
          subject.instance_variable_set(:@format, "yaml")
          subject.instance_variable_set(:@ext, "yaml")
          expect(bib).to receive(:to_yaml).and_return("---\nid: 123\n")
          expect(File).to receive(:write)
            .with("dir/rec-xml-names.yaml", "---\nid: 123\n", encoding: "UTF-8")
          subject.save_doc bib
          expect(index).to have_received(:add_or_update)
            .with(kind_of(::Pubid::W3c::Identifier), "dir/rec-xml-names.yaml")
        end
      end

      # Relaton::Index rejects the WHOLE index if one row fails to
      # deserialize, so a document whose id pubid cannot parse must stay out of
      # the index rather than poison every lookup. The document itself is still
      # written, so it is unindexed, not lost.
      context "when the primary id does not parse" do
        let(:docid) do
          Relaton::W3c::Docidentifier.new(
            type: "W3C", content: "not a W3C ref at all", primary: true
          )
        end

        before do
          allow(index).to receive(:add_or_update)
          allow(bib).to receive(:to_xml).with(no_args).and_return("<xml/>")
          allow(File).to receive(:write)
        end

        it "still writes the document" do
          expect(File).to receive(:write)
            .with("dir/rec-xml-names.xml", "<xml/>", encoding: "UTF-8")
          subject.save_doc bib
        end

        it "leaves it out of the index" do
          subject.save_doc bib
          expect(index).not_to have_received(:add_or_update)
        end

        it "records the failure under the id, not the output path" do
          subject.save_doc bib
          expect(subject.instance_variable_get(:@errors))
            .to include("not a W3C ref at all" =>
              "Unparseable primary id `not a W3C ref at all` was not " \
              "indexed (dir/rec-xml-names.xml)")
        end

        it "reports it at ERROR through report_errors" do
          subject.save_doc bib
          allow(subject).to receive(:gh_issue).and_return nil
          expect(subject).to receive(:log_error)
            .with(/Unparseable primary id `not a W3C ref at all`/)
          subject.report_errors
        end
      end

      context "when file already exists" do
        before do
          subject.instance_variable_get(:@files) << "dir/rec-xml-names.xml"
          allow(bib).to receive(:to_xml).with(no_args).and_return("<xml/>")
          allow(File).to receive(:write)
        end

        it "warns about duplicate" do
          expect { subject.save_doc bib }
            .to output(/File dir\/rec-xml-names.xml already exists/).to_stderr_from_any_process
        end

        it "suppresses warning with warn_duplicate: false" do
          expect { subject.save_doc bib, warn_duplicate: false }
            .not_to output.to_stderr_from_any_process
        end
      end
    end

    context "#file_name" do
      it "converts document ID to file path" do
        expect(subject.file_name("W3C REC-xml-names")).to eq "dir/rec-xml-names.xml"
      end

      it "handles special characters" do
        expect(subject.file_name("W3C CR/json:ld+11 test"))
          .to eq "dir/cr_json_ld_11_test.xml"
      end
    end
  end
end
