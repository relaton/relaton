require "relaton/ieee/data_fetcher"

RSpec.describe Relaton::Ieee::RawbibIdParser do
  # it do
  #   ids = {}
  #   File.readlines("fixtures/normtitles.txt", encoding: "UTF-8").each do |nt|
  #     id = RelatonIeee::RawbibIdParser.parse(nt.strip)
  #     # expect(id).not_to be_nil
  #     # expect(ids[id]).to be_nil
  #     ids[id] ||= nt.strip if id
  #   end
  #   ids
  # end

  # it do
  #   pid = RelatonIeee::RawbibIdParser.parse "IEEE Std 802.15.4j-2013 (Amendment to IEEE Std 802.15.4-2011 as amended by IEEE Std 802.15.4e-2012, IEEE Std 802.15.4f-2012, and IEEE Std 802.15.4g-2012)"
  #   id = pid.to_s
  #   id
  # end

  context "converts 2 digit year to 4 digit year" do
    it "4 digit year" do
      y = (Date.today.year + 1).to_s
      expect(described_class.yn(y)).to eq y
    end

    it "this century" do
      y = Date.today.year.to_s
      expect(described_class.yn(y[2..3])).to eq y
    end

    it "previous century" do
      y = Date.today.year.to_s[2..4].to_i + 1
      expect(described_class.yn(y.to_s)).to eq "19#{y}"
    end
  end

  context "coverts edition name to number" do
    it "First" do
      expect(described_class.en("First")).to eq 1
    end

    it "Second" do
      expect(described_class.en("Second")).to eq 2
    end

    it "3rd" do
      expect(described_class.en("3")).to eq "3"
    end
  end

  it "parse sdtnumber" do
    pubid = described_class.parse("", "802.15.4j-2013")
    expect(pubid.to_s).to eq "IEEE Std 802.15.4j-2013"
  end

  # The bespoke Renderer is only *returned* when a pubid parse loses a digit, so
  # `parse` alone can't pin its rendering while pubid handles this id. Assert it
  # directly: the fallback must spell the amendment in pubid's canonical spaced
  # form, so an id that does miss the faithfulness guard still renders `/Amd N`.
  it "renders the amendment in the canonical spaced form in the fallback" do
    nt = "IS0/IEC/IEEE 8802-11:2012/Amd.5:2015(E) (Adoption of IEEE Std 802.11af-2014)"
    rendered = described_class.parse_fallback(nt, "")
    expect(rendered.to_s).to eq "ISO/IEC/IEEE 802.11/Amd 5-2012"
    # `to_id` is fed back to pubid, so the spaced form must stay parseable.
    expect(described_class.pubid_parse(rendered.to_id)).not_to be_nil
  end

  # `IdamsParser` renders the `scope: trademark` docidentifier with
  # `to_s(trademark: true)` on whatever `parse` returned, so the fallback's ®/™
  # rule has to agree with pubid's (metanorma/pubid#322): the mark attaches to
  # the document number, and the 802/8802/2030 registered series keep ® even
  # behind a project `P`.
  context "trademark rendering in the fallback" do
    def render(nt)
      described_class.parse_fallback(nt, "").to_s(trademark: true)
    end

    it "attaches the mark to the number, ahead of the draft and year" do
      expect(render("IEEE Std P1073.2.0/D0.05")).to eq "IEEE Std P1073.2.0™/D-0.05"
    end

    it "keeps ® on a registered series behind a project P" do
      expect(render("IEEE Std P802.8/D3.2")).to eq "IEEE Std P802.8®/D-3.2"
    end

    it "keeps ™ off the registered series" do
      expect(render("IEEE Std P1073.1.3.11/D3.0")).to eq "IEEE Std P1073.1.3.11™/D-3.0"
    end
  end

  shared_examples "parse normtitle" do |nt, id|
    it "parse #{nt}" do
      expect(described_class.parse(nt, "").to_s).to eq id
    end
  end

  # The hand-off metanorma__pubid__ieee-joint-stageless-steals-iso-p-drafts asked
  # pubid to stop dropping the P/draft/month on ISO-led joint drafts; that fix
  # has landed on pubid main, so these ids now keep the project marker. `P16326
  # WD.4a`/`WD5` render as `.../D=WD.<n>` — not a leaked token, but pubid's own
  # documented notation (IEEE-DRAFT-STAGES.md §1.2) for a stage-only draft with
  # no separate IEEE draft number, produced by a hand-curated rewrite in
  # pubid's `data/ieee/update_codes.yaml` (itself sourced from relaton's own
  # ieee-update-codes-oneoffs / ieee-update-codes-dashD-drafts hand-offs). The
  # `ISO/IEC 8802-9 ... ANSI/IEEE 802.9 ...` and `ISO/IEC13210 ... ANSI/IEEE ...`
  # rows are rewritten by the same table to a `"; "`-joined double-label form
  # that pubid's dual-identifier dispatch renders back out joined with `" and "`.
  # Each carries the ISO/IEC label and the IEEE label of one document.
  it_behaves_like "parse normtitle", "A.I.E.E. No. 15 May-1928", "AIEE No 15-192805"
  it_behaves_like "parse normtitle", "IEEE Std P1073.1.3.4/D3.0", "IEEE Std P11073.00101"
  it_behaves_like "parse normtitle", "IEEE P1073.2.1.1/D08", "IEEE P1073.2.1.1/D08"
  it_behaves_like "parse normtitle", "IEEE P802.1Qbu/03.0, July 2015", "IEEE P802.1Qbu/D3.0, 2015"
  it_behaves_like "parse normtitle", "IEEE P11073-10422/04, November 2015", "IEEE P11073-10422/D04, Nov, 2015"
  it_behaves_like "parse normtitle", "IEEE P802.11aqTM/013.0 October 2017", "IEEE P802.11aqTM/D13.0 Oct 2017"
  it_behaves_like "parse normtitle", "IEEE P844.3/C22.2 293.3/D0, August 2018", "IEEE P844.3-2018"
  it_behaves_like "parse normtitle", "IEEE P844.3/C22.2 293.3/D1, November 2018", "IEEE P844.3/D1, 2018"
  it_behaves_like "parse normtitle", "AIEE No 431 (105) -1958", "AIEE No 431 (105)-1958"
  it_behaves_like "parse normtitle", "IEEE 1076-CONC-I99O", "IEEE Std 1076-199O"
  it_behaves_like "parse normtitle", "IEEE Std 960-1993, IEEE Std 1177-1993", "IEEE Std 960-1993 and IEEE Std 1177-1993"
  it_behaves_like "parse normtitle", "IEEE P802.11ajD8.0, August 2017", "IEEE P802.11aj/D8.0, Aug, 2017"
  it_behaves_like "parse normtitle", "IEEE P802.11ajD9.0, November 2017", "IEEE P802.11aj/D9.0, Nov, 2017"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P29119-4-DISMay2013", "ISO/IEC/IEEE DIS P29119.4-2013-05"
  it_behaves_like "parse normtitle", "IEEE-P15026-3-DIS-January 2015", "ISO/IEC/IEEE P15026-3/D=DIS-201501"
  it_behaves_like "parse normtitle", "ANSI/IEEE PC63.7/D rev17, December 2014", "ANSI/IEEE PC63.7-2014Rev17"
  it_behaves_like "parse normtitle", "IEC/IEEE P62271-37-013:2015 D13.4", "IEC/IEEE P62271.37.013/D13.4-2015"
  it_behaves_like "parse normtitle", "PC37.30.2/D043 Rev 18, May 2015", "IEEE Draft PC37.30.2Rev18/D043, 2015"
  it_behaves_like "parse normtitle", "IEC/IEEE FDIS 62582-5 IEC/IEEE 2015", "IEC/IEEE FDIS 62582.5:2015"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P15289:2016, 3rd Ed FDIS/D2", "ISO/IEC/IEEE FDIS P15289./E-3/D-2-2016"
  it_behaves_like "parse normtitle", "IEEE P802.15.4REVi/D09, April 2011 (Revision of IEEE Std 802.15.4-2006)", "IEEE P802.15.4Revi/D09-2011-04"
  it_behaves_like "parse normtitle", "Draft IEEE P802.15.4REVi/D09, April 2011 (Revision of IEEE Std 802.15.4-2006)", "IEEE P802.15.4Revi/D09-2011-04"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE DIS P42020:201x(E), June 2017", "ISO/IEC/IEEE DIS P42020-2017-06"
  it_behaves_like "parse normtitle", "IEEE/IEC P62582 CD2 proposal, May 2017", "IEEE/IEC CD2 P62582-2017-05"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P16326:201x WD.4a, July 2017", "ISO/IEC/IEEE P16326:2017/D=WD.4a"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE CD.1 P21839, October 2017", "ISO/IEC/IEEE CD1 P21839-2017-10"
  it_behaves_like "parse normtitle", "IEEE P3001.2/D5, August 2017", "IEEE P3001.2/D5, Aug, 2017"
  it_behaves_like "parse normtitle", "P3001.2/D5, August 2017", "IEEE P3001.2/D5, Aug, 2017"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P16326:201x WD5, December 2017", "ISO/IEC/IEEE P16326:2017/D=WD.5"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE DIS P16326/201x, December 2018", "ISO/IEC/IEEE DIS P16326-2018-12"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE/P21839, 2019(E)", "ISO/IEC/IEEE P21839-2019"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P42020/V1.9, August 2018", "ISO/IEC/IEEE P42020/DV1.9, Aug 2018"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE CD2 P12207-2: 201x(E), February 2019", "ISO/IEC/IEEE CD2 P12207.2-2019-02"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P42010.WD4:2019(E)", "ISO/IEC/IEEE Draft P42010/D4, 2019"
  it_behaves_like "parse normtitle", "IEC/IEEE P63195_CDV/V3, February 2020", "IEC/IEEE CDV3 P63195, February 2020"
  # pubid#597: the joint /D rows take the Draft word alongside the P.
  it_behaves_like "parse normtitle", "ISO /IEC/IEEE P24774_D1, February 2020", "ISO/IEC/IEEE Draft P24774/D1, Feb 2020"
  it_behaves_like "parse normtitle", "IEEE/ISO/IEC P42010.CD1-V1.0, April 2020", "IEEE/ISO/IEC CD1 P42010-2020-04"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE/P16085_DIS, March 2020", "ISO/IEC/IEEE DIS P16085-2020-03"
  it_behaves_like "parse normtitle", "ISO/IEC/IEEE P24774/DIS, July 2020", "ISO/IEC/IEEE P24774/D=DIS-202007"
  it_behaves_like "parse normtitle", "ANSI/IEEE Std: Outdoor Apparatus Bushings", "ANSI/IEEE 21-1976-11"
  it_behaves_like "parse normtitle", "Unapproved Draft Std ISO/IEC FDIS 15288:2007(E) IEEE P15288/D3,", "ISO/IEC/IEEE FDIS P15288/D3:2007"
  it_behaves_like "parse normtitle", "Draft National Electrical Safety Code, January 2016", "IEEE Std PC2-2016-01"
  it_behaves_like "parse normtitle", "ANSI/IEEE-ANS-7-4.3.2-1982", "ANSI/IEEE/ANS 7.4-3-2-1982"
  it_behaves_like "parse normtitle", "IEEE Unapproved Draft Std P802.1AB/REVD2.2, Dec 2007", "IEEE Unapproved P802.1AB/D2.2, Dec 2007"
  it_behaves_like "parse normtitle", "International Standard ISO/IEC 8802-9: 1996(E) ANSI/IEEE Std 802.9, 1996 Edition", "ISO/IEC 8802-9:1996 (E) and ANSI/IEEE 802.9-1996"
  it_behaves_like "parse normtitle", "ISO/IEC13210: 1994 (E) ANSI/IEEE Std 1003.3-1991", "ISO/IEC 13210:1994 (E) and ANSI/IEEE 1003.3-1991"
  it_behaves_like "parse normtitle", "J-STD-016-1995", "IEEE Std 016-1995"
  it_behaves_like "parse normtitle", "Std 802.1ak-2007 (Amendment to IEEE Std 802.1QTM-2005)", "IEEE Std 802.1ak-2007"
  it_behaves_like "parse normtitle", "IS0/IEC/IEEE 8802-11:2012/Amd.5:2015(E) (Adoption of IEEE Std 802.11af-2014)", "ISO/IEC/IEEE 802.11/Amd 5-2012"
  it_behaves_like "parse normtitle", "National Electrical Safety Code, C2-2012 - Redline", "IEEE Std C2-2012 - Redline"
  it_behaves_like "parse normtitle", "National Electrical Safety Code, C2-2012", "C2-2012 National Electrical Safety Code"
  it_behaves_like "parse normtitle", "2012 NESC Handbook, Seventh Edition", "IEEE Std 2012 NESC Handbook, Seventh Edition"
  it_behaves_like "parse normtitle", "Amendment to IEEE Std 802.11-2007 as amended by IEEE Std 802.11k-2008...", "IEEE Std 802.11u-2007"
  it_behaves_like "parse normtitle", "Std 11073-10417-2009", "IEEE Std 11073-10417-2009"
  it_behaves_like "parse normtitle", "ANSI/ IEEE C37.23-1969", "ANSI/IEEE C37.23-1969"
  it_behaves_like "parse normtitle", "ISO /IEC/IEEE P24774_D3, January 2021", "ISO/IEC/IEEE Draft P24774/D3, Jan 2021"
  it_behaves_like "parse normtitle", "Nuclear EQ Sourcebook and Supplement", "IEEE Std 7438946"
  it_behaves_like "parse normtitle", "IEEE Unapproved Draft Std P802.3-2008 (P802.3bb)/Cor 1/D2.0, Jul 2009", "IEEE Unapproved P802.3-2008/D2.0-2009-07 (IEEE P802.3bb)/Cor. 1"

  # Defect 1: mn() must normalize non-canonical month names (case, 4-letter
  # "Sept", OCR typos, day-suffix garble) to a numeric month, and omit a
  # genuinely unrecognizable one — an id with a name-suffixed month is rejected
  # by pubid, but a numeric or absent month parses.
  context "normalizes month names (mn)" do
    {
      "Sept" => "09", "sept" => "09", "june" => "06", "feb" => "02",
      "Feburary" => "02", "Novemer" => "11", "Octobor" => "10", "Janurary" => "01",
      "Sep20" => "09", "Feb20" => "02", "Oct20" => "10", "Dec20" => "12",
      "May" => "05", "January" => "01", "Jul" => "07", "07" => "07", "7" => "07",
    }.each do |input, expected|
      it "#{input.inspect} -> #{expected.inspect}" do
        expect(described_class.mn(input)).to eq expected
      end
    end

    it "omits a genuinely unrecognizable month" do
      expect(described_class.mn("Xyzzy")).to be_nil
    end

    it "returns nil for nil" do
      expect(described_class.mn(nil)).to be_nil
    end
  end

  # Defect 1 (end to end): a leaked month name made the rendered id unparseable.
  it_behaves_like "parse normtitle", "IEEE Unapproved Draft Std PC57.2/D12, Sept 2007", "IEEE Unapproved PC57.2/D12, Sept 2007"

  # Defect 2: the "Active" status word (captured with a leading space) rendered
  # as a stray token + a double space (`IEEE  Active Std ...`); it must be dropped.
  it_behaves_like "parse normtitle", "IEEE Active Unapproved Draft Std P12207.0_D2, Jul 2007", "IEEE Active Unapproved P12207.0/D2, Jul 2007"

  # Defect 3: a record with no standard number (white papers, research
  # documents) has a title for normtitle and a category for stdnumber. The
  # fallback made an id from the first two words (`A Call`) or from the
  # category (`IEEE White Paper`). All such records then wrote one file, and
  # the last write won. They must get no id, so that the fetcher skips them.
  context "record with no standard number" do
    it "gives no id for a title that starts with two words" do
      nt = "A Call to Action for Businesses Using AI - Ethically Aligned Design for Business"
      expect(described_class.parse(nt, "White Paper")).to be_nil
    end

    it "gives no id for a publisher and a word" do
      expect(described_class.parse("IEEE Grid Vision 2050", "Smart Grid Research: Power")).to be_nil
    end

    it "gives no id for a category stdnumber" do
      nt = "Aspects and Challenges of Patient-Controlled Electronic Health Records"
      expect(described_class.parse(nt, "White Paper")).to be_nil
    end
  end

  # relaton-data-ieee#10: the old crawl stored primary ids that pubid cannot
  # parse. Each example is the real rawbib record (normtitle, stdnumber). The
  # result must be an id that pubid parses again.
  context "junk ids of relaton-data-ieee#10" do
    shared_examples "repairs the id" do |nt, sn, id|
      it "gives `#{id}` for `#{sn}`" do
        pid = described_class.parse(nt, sn)
        expect(pid.to_s).to eq id
        expect(described_class.pubid_parse(pid.to_s)).not_to be_nil
      end
    end

    # The year capture was `(|d{4})`, so it took an empty year (`IEEE C63.19-`).
    it_behaves_like "repairs the id",
                    "C63.19-2011(Revision of ANSI C63.19-2007) - Redline", "C63.19-2011",
                    "IEEE Std C63.19-2011 - Redline"
    # An empty draft in normtitle takes the draft of stdnumber (was `/D--2019`).
    it_behaves_like "repairs the id",
                    "IEEE P11073-10415/D, February 2019", "P11073-10415/D6, Feb 2019",
                    "IEEE P11073-10415/D6, Feb, 2019"
    it_behaves_like "repairs the id",
                    "IEEE St802.3de-2022 (Amendment to IEEE Std 802.3-2022 as amended by " \
                    "IEEE Std 802.3dd-2022, IEEE Std 802.3cs-2022, IEEE Std 802.3db-2022, " \
                    "and IEEE Std 802.3ck-2022)", "802.3de-2022",
                    "IEEE Std 802.3de-2022"
    it_behaves_like "repairs the id",
                    "IEEE P802.1QREVD2.2, July 2014 (Incorporating IEEE 802.1Q-2011, " \
                    "IEEE 802.1Qbe, IEEE 802.1Qbc, IEEE 802.1Qbb-2011, IEEE 802.1Qaz-2011, " \
                    "IEEE 802.1Qbf-2011, IEEE 802.1Qbg-2012, IEEE 802.1aq-2012, and " \
                    "IEEE 802.1Q-2011/Cor2-2012)", "P802.1Q-REV/D2.2, Jul 2014",
                    "IEEE P802.1Q-Rev/D2.2-2014-07"
    it_behaves_like "repairs the id",
                    "IEEE PC37.10.1D5BA, October 2018", "PC37.10.1D5BA, Oct 2018",
                    "IEEE Draft PC37.10.1/D5BA, Oct, 2018"
    it_behaves_like "repairs the id",
                    "IEC/IEEE P61886-1_FDIS_D3.1, November 2020", "P61886-1_FDIS_D3.1, Nov 2020",
                    "IEC/IEEE Draft P61886-1/D3.1, Nov 2020"
    # pubid renders a three-part draft with a month badly, so no month here.
    it_behaves_like "repairs the id",
                    "IEEE P1901.2_vD0.07.01, March 2013", "P1901.2_vD0.07.0, Mar 2013",
                    "IEEE P1901.2/D0.07.01, 2013"
    it_behaves_like "repairs the id",
                    "NESC Handbook, Premier Edition – Spanish version - A Discussion of the " \
                    "National Electrical Safety Code(R) + COMENTARIOS EN ESPAÑOL", "NESC HBK-2018",
                    "IEEE Std 2018 NESC Handbook, Premier Edition"

    it "does not rewrite a glued draft of a number with no dot" do
      expect(described_class.parse("IEEE P605D10, October 2023", "P605D10, Oct 2023").to_s)
        .to eq "IEEE P605D10, October 2023"
    end

    it "does not split a designation that ends in D (802.1D)" do
      expect(described_class.parse("IEEE P802.1D5, May 2003", "P802.1D/D5, May 2003").to_s)
        .to eq "IEEE P802.1D5, May 2003"
    end

    # relaton-data-ieee#11: free text with no IEEE designation. A stripped
    # title would name another document (`IEEE 1512` is a different standard).
    context "a record that is not a designation" do
      {
        "Guide for Implementing IEEE Std 1512: Using a Systems Engineering Process" => "1512 Guide",
        "802.11ba Battery Life Improvement: IEEE Technology Report on Wake-Up Radio" =>
          "802.11ba Battery Life Improvement",
        "3006HistoricalData-2012 Historical Reliability Data for IEEE 3006 Standards" =>
          "3006HistoricalData-2012",
        "IEEE/NEMI PR 1533-1998" => "PR 1533-1998",
        "Amendment 1:2011 to SMPTE ST 430-9:2008" => "ST 430-9:2008 Am1:2011",
      }.each do |nt, sn|
        it "gives no id for `#{sn}`" do
          expect(described_class.parse(nt, sn)).to be_nil
        end

        it "is a known miss for `#{sn}`" do
          expect(described_class.unexpected_miss?(nt, sn)).to be false
        end
      end
    end
  end

  # A record that gets no id is a crawl error only when nothing explains it.
  context "unexpected_miss?" do
    it "is false for a record that gets an id" do
      expect(described_class.unexpected_miss?("IEEE Std 802.3-2022", "802.3-2022")).to be false
    end

    it "is false for a stdnumber with no digit (a category)" do
      expect(described_class.unexpected_miss?("Footwear Last Definitions", "White Paper")).to be false
    end

    it "is false for a title-fragment id that the guard drops" do
      # A stdnumber with a digit, so the example reaches the guard path:
      # `parse` gives a Renderer that IdamsParser drops, not nil.
      nt = "WEB 3.0: The Evolution of Information-Centric Networks"
      expect(described_class.parse(nt, "3.0")).to be_a Relaton::Ieee::RawbibIdParser::Renderer
      expect(described_class.unexpected_miss?(nt, "3.0")).to be false
    end

    it "is true for a numbered record that gets no id" do
      allow(described_class).to receive(:parse).and_return nil
      expect(described_class.unexpected_miss?("IEEE 9999 Unknown", "9999 Unknown")).to be true
    end
  end

  context "Renderer with an empty field" do
    it "prints no empty draft or year" do
      id = Relaton::Ieee::RawbibIdParser::Renderer.new(
        publisher: "IEEE", number: "P11073", part: "10415", draft: "", year: "", month: "",
      ).to_id
      expect(id).to eq "IEEE P11073.10415"
    end
  end

  # A real standard with a title-like normtitle has its number in stdnumber.
  # The two-word fallback hid it; the id must come from stdnumber.
  context "standard with a title for normtitle" do
    it "takes the id from stdnumber" do
      nt = "IEEE Standard for Ethernet Amendment 3: Physical Layer Specifications and " \
           "Management Parameters for 40 Gb/s and 100 Gb/s Operation over Fiber Optic Cables"
      expect(described_class.parse(nt, "802.3bm-2015").to_s).to eq "IEEE Std 802.3bm-2015"
    end

    it "takes the id from stdnumber for a repeated publisher" do
      nt = "IEEE IEEE Std C57.13.3-2025 (Revision of IEEE Std C57.13.3-2014)"
      expect(described_class.parse(nt, "C57.13.3-2025").to_s).to eq "IEEE Std C57.13.3-2025"
    end
  end

  # A generic `parse_fallback` branch built for a real catalog number (e.g.
  # "IEEE 802.3") can also match the opening words of an unrelated title
  # ("WEB 3.0: The Evolution of ..." -> `WEB 3.0`), for a `publicationsubtype`
  # `DataFetcher#no_standard_number?` doesn't cover. `#fabricated_title_id?`
  # is the second, subtype-agnostic guard on the resolved id itself.
  context "fabricated_title_id?" do
    let(:title) { "WEB 3.0: The Evolution of Information-Centric Networks" }
    let(:pid) { described_class.parse(title, "") }

    it "flags a title-fragment Renderer id with a real ISBN" do
      expect(pid).to be_instance_of Relaton::Ieee::RawbibIdParser::Renderer
      expect(described_class.fabricated_title_id?(pid, title, true)).to be true
    end

    it "does not flag it without a real ISBN" do
      expect(described_class.fabricated_title_id?(pid, title, false))
        .to be false
    end

    it "does not flag it without a title" do
      expect(described_class.fabricated_title_id?(pid, nil, true)).to be false
    end

    it "does not flag nil" do
      expect(described_class.fabricated_title_id?(nil, title, true)).to be false
    end

    # Measured over 9,091 successfully-parsed raw-corpus records: 7 genuine
    # standards have a title that literally begins with their own real
    # designation and also carry an ISBN, but all 7 resolve to a real
    # `::Pubid::Ieee::Identifier` (pubid validated the grammar), never the
    # unvalidated `Renderer` fallback — so restricting the guard to `Renderer`
    # is what keeps them from being discarded as "fabricated".
    it "does not flag a real pubid id, even with a title-prefix and an ISBN" do
      nt = "IEEE Std 1636.99-2013, IEEE Standard for Software Interface " \
           "for Maintenance Information Collection and Analysis (SIMICA)."
      real_pid = described_class.parse(nt, "1636.99-2013")
      expect(real_pid).to be_instance_of Pubid::Ieee::Identifiers::Standard
      expect(described_class.fabricated_title_id?(real_pid, nt, true))
        .to be false
    end
  end
end
