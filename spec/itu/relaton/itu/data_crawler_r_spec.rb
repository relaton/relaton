require "relaton/itu/data_crawler_r"
require "relaton/itu/data_fetcher"

# The ITU-R crawl prototype (issue #75).
#
# **One cassette per example, deliberately.** VCR re-records per cassette
# *insertion*, so a cassette shared across several examples is truncated to the
# first example's requests when the suite is re-recorded —
# verified: `itu_r_rec_bo` went from 10 interactions to 1 and took 15 examples
# down with it. Each cassette below is therefore owned by exactly one example,
# which is what lets the refresh work as intended (see the cassette conventions
# in the repo-root CLAUDE.md). The counts and dates are what the live pages
# returned when the cassette was recorded; when a refresh makes one fail, ITU
# published something and the expectation is what gets reconciled.
describe Relaton::Itu::DataCrawlerR do
  subject { described_class.new delay: 0 }

  it "enumerates every ITU-R recommendation series",
     :aggregate_failures, vcr: { cassette_name: "itu_r_rec_series_index" } do
    series = subject.series
    expect(series.size).to eq 16
    expect(series.first(4)).to eq %w[BO BR BS BT]
    expect(series).to include "BO"
  end

  it "walks the BO recommendation series end to end",
     :aggregate_failures, vcr: { cassette_name: "itu_r_rec_bo" } do
    docs = subject.documents "BO"
    expect(docs.size).to eq 54
    expect(docs.first[:id]).to eq "R-REC-BO.566"
    expect(docs).to include(
      id: "R-REC-BO.1130", code: "BO.1130",
      title: a_string_matching(/^Systems for digital satellite broadcasting/),
    )
    # the red suppression note is not part of the title
    expect(docs.find { |d| d[:id] == "R-REC-BO.566" }[:title])
      .to eq "Terminology relating to the use of space communication techniques for broadcasting"

    eds = subject.editions "R-REC-BO.1130"
    expect(eds.map { |e| e[:code] }).to eq [
      "BO.1130-5 (02/2026)", "BO.1130-4 (04/2001)", "BO.1130-3 (07/00)",
      "BO.1130-2 (10/99)", "BO.1130-1 (10/95)", "BO.1130-0 (08/94)"
    ]
    expect(eds.first[:id]).to eq "R-REC-BO.1130-5-202602-I"
    expect(eds.first[:status]).to match(/In force/)
    expect(eds.last[:status]).to match(/Superseded/)

    # a single-edition document's code carries no -0, though its id does
    single = subject.editions "R-REC-BO.1212"
    expect(single.size).to eq 1
    expect(single.first[:code]).to eq "BO.1212 (10/95)"
    expect(single.first[:id]).to eq "R-REC-BO.1212-0-199510-I"

    expect(subject.edition("R-REC-BO.1130-5-202602-I")).to eq(
      date: "2026-02-18",
      pdf: "https://www.itu.int/dms_pubrec/itu-r/rec/bo/R-REC-BO.1130-5-202602-I!!PDF-E.pdf",
    )
    # some older editions are Word-only: the deep page is the authority, so no
    # source beats a fabricated !!PDF-E.pdf URL
    expect(subject.edition("R-REC-BO.1130-0-199408-S")).to eq(date: "1994-08-15", pdf: nil)

    # ITU served R-REC-BO.1130-4-200104-S as a 200 with an empty body when the
    # cassette was recorded — a degraded deep crawl must not look clean.
    items = nil
    expect { items = subject.harvest("BO", only: %w[R-REC-BO.1130 R-REC-BO.1212]) }
      .to output(%r{No date on .*BO\.1130-4}).to_stderr_from_any_process

    ids = items.map { |i| i.docidentifier.find(&:primary).content }
    expect(items.size).to eq 7
    expect(items).to all(be_instance_of(Relaton::Itu::ItemData))
    expect(ids).to eq [
      "ITU-R BO.1130-5", "ITU-R BO.1130-4", "ITU-R BO.1130-3", "ITU-R BO.1130-2",
      "ITU-R BO.1130-1", "ITU-R BO.1130-0", "ITU-R BO.1212"
    ]

    bib = items.first
    expect(bib.title.first.content).to match(/^Systems for digital satellite broadcasting/)
    expect(bib.date.first.type).to eq "published"
    expect(bib.date.first.at.to_s).to eq "2026-02-18"
    expect(bib.source.first.content.to_s)
      .to eq "https://www.itu.int/dms_pubrec/itu-r/rec/bo/R-REC-BO.1130-5-202602-I!!PDF-E.pdf"
    expect(bib.ext.doctype.content).to eq "recommendation"
    expect(bib.ext.flavor).to eq "itu"

    # the empty-body edition degrades to the id's YYYYMM rather than losing its date
    expect(items.find { |i| i.docidentifier.find(&:primary).content == "ITU-R BO.1130-4" }
                .date.first.at.to_s).to eq "2001-04"
    # and the PDF-less one stays sourceless
    expect(items.find { |i| i.docidentifier.find(&:primary).content == "ITU-R BO.1130-0" }
                .source).to be_empty

    # What makes this a proof rather than a demo: the harvested ids land on the
    # published dataset's own filenames and every one of them indexes.
    fetcher = Relaton::Itu::DataFetcher.new "data", "yaml"
    expect(ids.map { |id| fetcher.output_file id }).to eq %w[
      data/itu-r-bo-1130-5.yaml data/itu-r-bo-1130-4.yaml data/itu-r-bo-1130-3.yaml
      data/itu-r-bo-1130-2.yaml data/itu-r-bo-1130-1.yaml data/itu-r-bo-1130-0.yaml
      data/itu-r-bo-1212.yaml
    ]
    expect(ids.map { |id| fetcher.pubid id }).to all(be_truthy)
  end

  it "skips the per-edition requests when deep is false",
     :aggregate_failures, vcr: { cassette_name: "itu_r_rec_bo_shallow" } do
    expect(subject).not_to receive(:edition)

    bib = subject.harvest("BO", only: %w[R-REC-BO.1130], deep: false).first
    # Month precision from the id's YYYYMM, and the PDF URL derived from it.
    expect(bib.date.first.at.to_s).to eq "2026-02"
    expect(bib.source.first.content.to_s)
      .to eq "https://www.itu.int/dms_pubrec/itu-r/rec/bo/R-REC-BO.1130-5-202602-I!!PDF-E.pdf"
  end

  it "enumerates the report series (14 — no SNG or V)",
     vcr: { cassette_name: "itu_r_rep_series_index" } do
    expect(subject.series("R-REP")).to eq %w[BO BR BS BT F M P RA RS S SA SF SM TF]
  end

  # Reports live under /pub instead of /rec and date their files rather than
  # their approval — which is what makes them reproduce the published `date:`
  # exactly, where recommendations cannot.
  it "walks the BO report series end to end",
     :aggregate_failures, vcr: { cassette_name: "itu_r_rep_bo" } do
    docs = subject.documents "BO", family: "R-REP"
    expect(docs.size).to eq 36
    # Reports must land in the same cells as recommendations do — the title in
    # the second — or a family would silently harvest blank titles.
    expect(docs.first).to eq(id: "R-REP-BO.215", code: "BO.215",
                             title: "Systems for the broadcasting satellite service (sound and television)")

    eds = subject.editions "R-REP-BO.1227"
    expect(eds.map { |e| e[:code] }).to eq ["BO.1227-2 (1998)", "BO.1227-1 (1994)"]
    expect(eds.first[:title]).to eq "Satellite broadcasting systems of integrated services digital broadcasting"
    expect(eds.first[:status]).to eq "In force (Main)"

    # The page displays "BO.2006-0 (1995)" even though its id is
    # R-REP-BO.2006-1995, so the displayed-code rule needs no family special case.
    expect(subject.editions("R-REP-BO.2006").map { |e| e[:code] }).to eq ["BO.2006-0 (1995)"]

    expect(subject.edition("R-REP-BO.1227-2-1998")).to eq(
      date: "1998-01",
      pdf: "https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-BO.1227-2-1998-PDF-E.pdf",
    )

    items = subject.harvest "BO", family: "R-REP", only: %w[R-REP-BO.1227 R-REP-BO.2006]
    expect(items.map { |i| i.docidentifier.find(&:primary).content })
      .to eq ["Report ITU-R BO.1227-2", "Report ITU-R BO.1227-1", "Report ITU-R BO.2006-0"]
    expect(items.map { |i| i.date.first.at.to_s }).to eq %w[1998-01 1994-01 1995-01]
    expect(items.map { |i| i.ext.doctype.content }).to all(eq("technical-report"))
    expect(items.first.source.first.content.to_s)
      .to eq "https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-BO.1227-2-1998-PDF-E.pdf"

    fetcher = Relaton::Itu::DataFetcher.new "data", "yaml"
    expect(items.map { |i| fetcher.output_file i.docidentifier.find(&:primary).content })
      .to eq %w[data/report-itu-r-bo-1227-2.yaml data/report-itu-r-bo-1227-1.yaml
              data/report-itu-r-bo-2006-0.yaml]
  end

  it "falls back to the id's year and derived PDF when deep is false for a report",
     :aggregate_failures, vcr: { cassette_name: "itu_r_rep_bo_shallow" } do
    # A report id ends in its publication year, so shallow mode loses only the
    # month — no per-edition request at all.
    expect(subject).not_to receive(:edition)

    bib = subject.harvest("BO", family: "R-REP", only: %w[R-REP-BO.1227], deep: false).first
    expect(bib.date.first.at.to_s).to eq "1998"
    expect(bib.source.first.content.to_s)
      .to eq "https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-BO.1227-2-1998-PDF-E.pdf"
  end

  # Resolutions are flat — /pub/R-RES/en links all 75 documents with no grouping
  # level — and their docid comes from the page id, because the displayed code
  # ("Res.1-9 (2023)") is not the form ITU cites ("Resolution ITU-R 1-9").
  it "walks the flat Resolution family", :aggregate_failures,
     vcr: { cassette_name: "itu_r_res" } do
    expect(subject.series("R-RES")).to eq [nil] # no grouping level at all

    docs = subject.documents nil, family: "R-RES"
    expect(docs.size).to eq 73
    expect(docs.first).to include(id: "R-RES-R.1", code: "Res.1")

    eds = subject.editions "R-RES-R.1"
    expect(eds.first).to include(id: "R-RES-R.1-9-2023", code: "Res.1-9 (2023)")

    items = subject.harvest nil, family: "R-RES", only: %w[R-RES-R.1]
    ids = items.map { |i| i.docidentifier.find(&:primary).content }
    expect(ids.first(3)).to eq ["Resolution ITU-R 1-9", "Resolution ITU-R 1-8", "Resolution ITU-R 1-7"]
    expect(items.map { |i| i.ext.doctype.content }).to all(eq("resolution"))

    fetcher = Relaton::Itu::DataFetcher.new "data", "yaml"
    expect(fetcher.output_file(ids.first)).to eq "data/resolution-itu-r-1-9.yaml"
  end

  # Questions nest one level deeper: the family index lists study groups, and a
  # Question docid ends in a colon ("ITU-R 202-2/1:").
  it "walks the Question family through its study groups", :aggregate_failures,
     vcr: { cassette_name: "itu_r_que" } do
    expect(subject.series("R-QUE")).to eq %w[SG01 SG03 SG04 SG05 SG06 SG07]

    docs = subject.documents "SG01", family: "R-QUE"
    expect(docs.size).to eq 41
    expect(docs.map { |d| d[:id] }).to include "R-QUE-SG01.202"

    items = subject.harvest "SG01", family: "R-QUE", only: %w[R-QUE-SG01.202]
    expect(items.map { |i| i.docidentifier.find(&:primary).content }).to eq ["ITU-R 202-2/1:"]
    expect(items.first.ext.doctype.content).to eq "question"
    # A Question edition page offers no PDF of its own, and no URL is invented.
    expect(items.first.source).to be_empty

    fetcher = Relaton::Itu::DataFetcher.new "data", "yaml"
    expect(fetcher.output_file("ITU-R 202-2/1:")).to eq "data/itu-r-202-2-1.yaml"
  end

  # Handbooks are flat like Resolutions but publish the least of any family: the
  # index carries the title (no number — that is in the id alone), the leaf
  # carries a year that can contradict its own id ("2014" for R-HDB-43-2013),
  # and no page carries a date. So both the docid and the date come from the id,
  # and the title descends from the index row.
  it "walks the flat Handbook family", :aggregate_failures,
     vcr: { cassette_name: "itu_r_hdb" } do
    expect(subject.series("R-HDB")).to eq [nil]

    docs = subject.documents nil, family: "R-HDB"
    expect(docs.size).to eq 45
    # The anchor holds the title, so it lands in :title as well as :code.
    expect(docs).to include(id: "R-HDB-43", code: "Space Research Communications",
                            title: "Space Research Communications")

    eds = subject.editions "R-HDB-43"
    expect(eds.map { |e| e.values_at(:id, :code) })
      .to eq [%w[R-HDB-43-2026 2026], ["R-HDB-43-2013", "2014"], ["R-HDB-43-2002", "Edition of 2002"]]

    items = subject.harvest nil, family: "R-HDB", only: %w[R-HDB-43]
    ids = items.map { |i| i.docidentifier.find(&:primary).content }
    # 2013, not the "2014" the page displays.
    expect(ids).to eq ["ITU-R 43.HDB (2026)", "ITU-R 43.HDB (2013)", "ITU-R 43.HDB (2002)"]
    expect(items.map { |i| i.ext.doctype.content }).to all(eq("handbook"))
    expect(items.map { |i| i.date.first.at.to_s }).to eq %w[2026 2013 2002]
    expect(items.map { |i| i.title.first.content }).to all(eq("Space Research Communications"))

    fetcher = Relaton::Itu::DataFetcher.new "data", "yaml"
    expect(fetcher.output_file(ids.first)).to eq "data/itu-r-43-hdb-2026.yaml"
  end

  # A Handbook edition page has no date to offer, so falling back to the id is
  # the normal path — warning about it would cry wolf on every record.
  it "does not warn about a missing date for a family dated from its id" do
    allow(subject).to receive(:documents).and_return [{ id: "R-HDB-43", title: "Space Research Communications" }]
    allow(subject).to receive(:editions).and_return [{ id: "R-HDB-43-2013", code: "2014" }]
    allow(subject).to receive(:edition).and_return({ date: nil, pdf: nil })
    expect(Relaton::Itu::Util).not_to receive(:warn)

    item = subject.harvest(nil, family: "R-HDB").first
    expect(item.date.first.at.to_s).to eq "2013"
  end

  # /rec/R-REC-M.2083/en, verbatim: one edition, two rows — the second a `…-P`
  # id whose displayed Number is the associated Question. Harvesting it would
  # mint "ITU-R M.5/BL/22" as a Recommendation.
  it "ignores the Question row ITU lists alongside an edition" do
    html = <<~HTML
      <html><body><table>
        <tr><td><a href="./recommendation.asp?lang=en&parent=R-REC-M.2083-0-201509-I"><strong>M.2083-0 (09/2015)</strong></a></td>
            <td>IMT Vision</td><td>In force <b>(Main)</b></td></tr>
        <tr><td><a href="./recommendation.asp?lang=en&parent=R-REC-M.2083-0-201509-P"><strong>M.5/BL/22 (09/2015)</strong></a></td>
            <td>IMT Vision</td><td>In force</td></tr>
      </table></body></html>
    HTML
    page = Relaton::Core::HttpPage.new(html, uri: "https://www.itu.int/rec/R-REC-M.2083/en", status: 200)
    allow(subject).to receive(:get).and_return page

    expect(subject.editions("R-REC-M.2083").map { |e| e[:code] }).to eq ["M.2083-0 (09/2015)"]
  end

  # /pub/R-REP-BT.2526-1-2024/en, verbatim: the "add to cart" control's href is
  # javascript that embeds both the edition id and PDF-E. Handing it to URI#merge
  # raises URI::InvalidURIError — which killed the whole R-REP-BT series once.
  it "ignores an add-to-cart javascript href that names the PDF" do
    html = <<~HTML
      <html><body>
        <table><tr><td>PDF (acrobat)</td><td>2024-06-01</td></tr></table>
        <a href="\n javascript:addcart('','0','','ENGLISH','electronic','R-REP-BT.2526-1-2024-PDF-E','R-REP-BT.2526-1-2024','2')\n">Add to cart</a>
        <a href="/dms_pub/itu-r/opb/rep/R-REP-BT.2526-1-2024-PDF-E.pdf">PDF</a>
      </body></html>
    HTML
    page = Relaton::Core::HttpPage.new(html, uri: "https://www.itu.int/pub/R-REP-BT.2526-1-2024/en", status: 200)
    allow(subject).to receive(:get).and_return page

    expect(subject.edition("R-REP-BT.2526-1-2024")).to eq(
      date: "2024-06",
      pdf: "https://www.itu.int/dms_pub/itu-r/opb/rep/R-REP-BT.2526-1-2024-PDF-E.pdf",
    )
  end

  # Every /pub page carries a QUICK LINKS sidebar whose "Publication Catalogue"
  # entry is itself a `…-PDF-E.pdf`. On a report edition with no English PDF of
  # its own, an unanchored match would hand that catalogue URL to the record —
  # and DataMergeR would then backfill it into the dataset permanently.
  it "ignores the catalogue PDF when a report edition offers none of its own" do
    html = <<~HTML
      <html><body>
        <table><tr><td>PDF (acrobat)</td><td>1990-01-01</td></tr></table>
        <a href="/dms_pub/itu-s/opb/gen/S-GEN-CAT.OL-2025-PDF-E.pdf">Publication Catalogue</a>
      </body></html>
    HTML
    page = Relaton::Core::HttpPage.new(html, uri: "https://www.itu.int/pub/R-REP-BO.215-7-1990/en", status: 200)
    allow(subject).to receive(:get).and_return page

    expect(subject.edition("R-REP-BO.215-7-1990")).to eq(date: "1990-01", pdf: nil)
  end

  # All five ITU-R families are implemented. Anything else — an ITU-T id handed
  # in by mistake, a family ITU adds later — needs its own URL templates and
  # date rule, so #config raises rather than guess at them.
  it "rejects a family it does not implement" do
    expect { subject.series("T-REC") }.to raise_error ArgumentError, /unknown ITU-R family/
  end

  context "throttling" do
    # Measured over a 49-minute full run: ITU rate-limits /rec with 503 and /pub
    # with a 302 to notfound.aspx. The second is why 14 report series once came
    # back empty instead of failing.
    # A real governor, so the throttle classification and the retry-behind-the-
    # cooldown are genuinely exercised — but with a no-op sleeper, because its
    # cooldowns are on the minute scale a WAF ban actually needs.
    let(:governor) { Relaton::Itu::Governor.new sleeper: ->(_secs) {} }
    subject { described_class.new delay: 0, governor: governor }

    before { allow(subject).to receive(:sleep) } # don't wait out the backoff

    def page(uri)
      link = '<a href="./recommendation.asp?lang=en&parent=R-REC">Up</a>'
      Relaton::Core::HttpPage.new("<html><body>#{link}</body></html>", uri: uri)
    end

    def answer(html, uri)
      Relaton::Core::HttpPage.new(html, uri: uri)
    end

    def serve(*pages)
      allow_any_instance_of(Relaton::Core::HttpAgent)
        .to receive(:get).and_return(*pages)
    end

    context "when a block page arrives with HTTP 200" do
      let(:url) { "https://www.itu.int/rec/R-REC-BR/en" }
      let(:block_html) do
        "<html><head><title>Sorry</title><script>var a = 1;</script></head>" \
          "<body><p>Traffic\n\n   refused</p> Ref: 42</body></html>"
      end

      it "throttles the pool and returns the good page that follows" do
        good = page url
        serve answer(block_html, url), good

        expect(subject.send(:get, url)).to eq good
        expect(governor.throttle_count).to eq 1
        expect(governor.throttle_rounds).to eq 0
      end

      it "raises with the page's text when the block persists" do
        serve answer(block_html, url)

        expect { subject.documents "BR" }
          .to raise_error Relaton::RequestError,
                          /Could not access .*Sorry Traffic refused Ref: 42/
        expect(governor.throttle_count).to eq described_class::RETRIES + 1
      end

      it "is not fooled by a block page that echoes the requested URL" do
        echo = %(<a href="#{url}">#{url}</a>)
        serve answer("<html><body>Refused: #{echo}</body></html>", url)

        expect { subject.send(:get, url) }
          .to raise_error Relaton::RequestError, /Refused/
      end

      it "reports a block page whose bytes are not valid UTF-8" do
        serve answer("<html><body>Acc\xE8s refus\xE9</body></html>".b, url)

        expect { subject.send(:get, url) }
          .to raise_error Relaton::RequestError,
                          /Could not access .*Acc.*s refus/
      end
    end

    it "accepts a family index, whose only ITU-R links are to other groups" do
      url = "https://www.itu.int/pub/R-REC/en"
      link = '<a href="/rec/R-REC-BO/en">BO</a>'
      index = answer("<html><body>#{link}</body></html>", url)
      serve index

      expect(subject.send(:get, url)).to eq index
      expect(governor.throttle_count).to eq 0
    end

    context "when an empty page arrives with HTTP 200" do
      let(:group_url) { "https://www.itu.int/rec/R-REC-BO/en" }
      let(:group_html) do
        <<~HTML
          <html><body><table><tr>
            <td><a href="./recommendation.asp?lang=en&parent=R-REC-BO.566">BO.566</a></td>
            <td>Terminology</td>
          </tr></table></body></html>
        HTML
      end

      it "throttles the pool and returns the rows of the good page after it" do
        serve answer("", group_url), answer(group_html, group_url)

        expect(subject.documents("BO"))
          .to eq [{ id: "R-REC-BO.566", code: "BO.566", title: "Terminology" }]
        expect(governor.throttle_count).to eq 1
      end

      it "raises when a group page stays empty" do
        serve answer("", group_url)

        expect { subject.documents "BO" }
          .to raise_error Relaton::RequestError, /Could not access .*empty page/
      end

      it "raises when a document page stays empty" do
        serve answer(" \n", "https://www.itu.int/rec/R-REC-BO.566/en")

        expect { subject.editions "R-REC-BO.566" }
          .to raise_error Relaton::RequestError, /Could not access .*empty page/
      end

      it "raises when a family index stays empty" do
        serve answer("", "https://www.itu.int/pub/R-REC/en")

        expect { subject.series }
          .to raise_error Relaton::RequestError, /Could not access .*empty page/
      end

      it "tolerates an edition page, which ITU does serve empty" do
        id = "R-REC-BO.1130-4-200104-S"
        serve answer("", "https://www.itu.int/rec/#{id}/en")

        expect(subject.edition(id)).to eq(date: nil, pdf: nil)
        expect(governor.throttle_count).to eq 0
      end

      it "still throttles on a block page served for an edition" do
        serve answer("<html><body>Refused</body></html>",
                     "https://www.itu.int/rec/R-REC-BO.1130-4-200104-S/en")

        expect { subject.edition "R-REC-BO.1130-4-200104-S" }
          .to raise_error Relaton::RequestError, /Refused/
      end
    end

    it "warns about a good page with no editions instead of throttling" do
      serve page("https://www.itu.int/rec/R-REC-BO.1130/en")

      editions = nil
      expect { editions = subject.editions "R-REC-BO.1130" }
        .to output(/no editions of R-REC-BO.1130 found/)
        .to_stderr_from_any_process
      expect(editions).to eq []
      expect(governor.throttle_count).to eq 0
    end

    it "retries a soft block that lands on notfound and succeeds" do
      good = page "https://www.itu.int/pub/R-REP-BO/en"
      expect_any_instance_of(Relaton::Core::HttpAgent).to receive(:get).twice
        .and_return(page("https://www.itu.int/en/publications/pages/notfound.aspx"), good)

      expect(subject.send(:get, "https://www.itu.int/pub/R-REP-BO/en")).to eq good
      # The retry now waits behind the POOL's cooldown rather than this thread's
      # own linear backoff, which is the point: one worker's soft block has to
      # hold back every other worker, not just itself.
      expect(governor.throttle_count).to eq 1
      expect(governor.throttle_rounds).to eq 0 # the success released it
    end

    it "gives up after RETRIES and raises rather than reporting an empty series" do
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get)
        .and_return page("https://www.itu.int/en/publications/pages/notfound.aspx")

      expect { subject.documents "BO", family: "R-REP" }
        .to raise_error Relaton::RequestError, /Could not access/
    end

    it "retries a transient 503" do
      # What ITU actually returned for /rec under load, verbatim:
      # "503 => Net::HTTPServiceUnavailable for … -- unhandled response"
      good = page "https://www.itu.int/rec/R-REC-BO/en"
      unavailable = Relaton::Core::HttpPage.new("", uri: "https://www.itu.int/rec/R-REC-BO/en", status: 503)
      calls = 0
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get) do
        calls += 1
        raise Relaton::Core::HttpError.new(unavailable.status, unavailable) if calls == 1

        good
      end

      expect(subject.send(:get, "https://www.itu.int/rec/R-REC-BO/en")).to eq good
      expect(calls).to eq 2
    end

    it "wraps a persistent transport failure in a RequestError" do
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get).and_raise SocketError
      expect { subject.series }.to raise_error Relaton::RequestError, /Could not access/
    end

    it "reports a throttle to the governor, and a recovery too" do
      # A rate limit is a POOL event: one worker's 503 has to pause every other
      # worker, not just retry on this thread.
      governor = instance_double(Relaton::Itu::Governor, wait: 0, exhausted?: false, throttle_rounds: 1)
      crawler = described_class.new delay: 0, governor: governor
      allow(crawler).to receive(:sleep)
      good = page "https://www.itu.int/rec/R-REC-BO/en"
      unavailable = Relaton::Core::HttpPage.new("", uri: "https://www.itu.int/rec/R-REC-BO/en", status: 503)
      calls = 0
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get) do
        calls += 1
        raise Relaton::Core::HttpError.new(unavailable.status, unavailable) if calls == 1

        good
      end

      expect(governor).to receive(:throttled!).once.and_return(false)
      expect(governor).to receive(:succeeded!).once
      crawler.send(:get, "https://www.itu.int/rec/R-REC-BO/en")
    end

    it "does not open a pool-wide cooldown for a missing document" do
      governor = instance_double(Relaton::Itu::Governor, wait: 0, exhausted?: false, succeeded!: nil, throttle_rounds: 1)
      crawler = described_class.new delay: 0, governor: governor
      allow(crawler).to receive(:sleep)
      missing = Relaton::Core::HttpPage.new("", uri: "https://www.itu.int/rec/R-REC-BO.999/en", status: 404)
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get).and_raise Relaton::Core::HttpError.new(missing.status, missing)

      expect(governor).not_to receive(:throttled!)
      expect { crawler.send(:get, "https://www.itu.int/rec/R-REC-BO.999/en") }
        .to raise_error Relaton::RequestError
    end

    it "marks the /pub soft block so the governor can tell it from a 404" do
      governor = instance_double(Relaton::Itu::Governor, wait: 0, exhausted?: false, succeeded!: nil, throttle_rounds: 1)
      crawler = described_class.new delay: 0, governor: governor
      allow(crawler).to receive(:sleep)
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get)
        .and_return page("https://www.itu.int/en/publications/pages/notfound.aspx")

      expect(described_class::SoftBlock.ancestors).to include Relaton::Itu::Governor::SoftBlock
      expect(governor).to receive(:throttled!).at_least(:once).and_return(false)
      expect { crawler.send(:get, "https://www.itu.int/pub/R-REP-BO/en") }
        .to raise_error Relaton::RequestError
    end

    it "stops issuing requests once the governor has given up" do
      # The direct answer to the 6 h timeout: a banned crawl must fail fast
      # rather than grind out its remaining hours.
      governor = instance_double(Relaton::Itu::Governor, wait: 0, exhausted?: true)
      crawler = described_class.new delay: 0, governor: governor
      expect_any_instance_of(Relaton::Core::HttpAgent).not_to receive(:get)
      expect { crawler.send(:get, "https://www.itu.int/rec/R-REC-BO/en") }
        .to raise_error Relaton::RequestError, /abandoned/
    end

    it "paces every attempt, and waits on the shared cooldown first" do
      pacer = instance_double(Relaton::Core::Pacer, wait: 0)
      governor = instance_double(Relaton::Itu::Governor, exhausted?: false, succeeded!: nil)
      crawler = described_class.new delay: 0, pacer: pacer, governor: governor
      good = page "https://www.itu.int/rec/R-REC-BO/en"
      allow_any_instance_of(Relaton::Core::HttpAgent).to receive(:get).and_return good

      expect(governor).to receive(:wait).ordered
      expect(pacer).to receive(:wait).ordered
      crawler.send(:get, "https://www.itu.int/rec/R-REC-BO/en")
    end
  end

  context "the worker pool" do
    subject { described_class.new delay: 0, concurrency: 4 }

    it "keeps results in input order" do
      expect(subject.send(:in_parallel, (1..50).to_a) { |n| n * 2 })
        .to eq (1..50).map { |n| n * 2 }
    end

    it "stays on the serial path at concurrency 1" do
      serial = described_class.new delay: 0, concurrency: 1
      expect(Thread).not_to receive(:new)
      expect(serial.send(:in_parallel, [1, 2, 3]) { |n| n + 1 }).to eq [2, 3, 4]
    end

    it "re-raises a worker's error without deadlocking" do
      # The failure mode that would hang CI: a worker that stops draining lets
      # the SizedQueue fill and blocks the producer's poison pills forever.
      Timeout.timeout(20) do
        expect { subject.send(:in_parallel, (1..200).to_a) { |n| raise ArgumentError, "boom" if n == 3; n } }
          .to raise_error ArgumentError, "boom"
      end
    end

    it "stops feeding the queue once an item has failed" do
      done = Queue.new
      expect do
        subject.send(:in_parallel, (1..400).to_a) do |n|
          raise ArgumentError if n == 2

          done << n
        end
      end.to raise_error ArgumentError
      expect(done.size).to be < 400
    end

    it "gives every worker its own HTTP agent" do
      # Sharing one agent across the pool would let one worker's request state
      # leak into another's.
      agents = []
      allow(described_class).to receive(:agent) { Relaton::Core::HttpAgent.new.tap { |a| agents << a } }
      seen = Queue.new
      subject.send(:in_parallel, (1..40).to_a) { seen << subject.send(:agent).object_id }
      ids = []
      ids << seen.pop until seen.empty?
      # One agent per worker, all distinct, and no item ever ran on the
      # crawler's shared serial agent. Which worker happens to drain the queue
      # is not asserted: with a fast block one worker legitimately takes it all.
      expect(agents.size).to eq 4
      expect(agents.map(&:object_id).uniq.size).to eq 4
      expect(ids.uniq - agents.map(&:object_id)).to be_empty
    end
  end
end
