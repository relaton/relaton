# frozen_string_literal: true

require "relaton/oasis/data_fetcher"

RSpec.describe Relaton::Oasis::DataParserUtils do
  let(:node) do
    Moxml.new.parse_html(
      "<details><summary><div><h2>T</h2></div></summary></details>",
    )
      .at_xpath("//details")
  end
  let(:parser) { Relaton::Oasis::DataParser.new(node) }
  let(:agent) { instance_double(Relaton::Core::HttpAgent) }
  let(:url) { "https://example.com/doc.html" }

  describe "errors guards" do # rubocop:disable Metrics/BlockLength
    let(:errors) { Hash.new(true) }

    it "sets @errors[:contributor] to false on success" do
      dp = Relaton::Oasis::DataParser.new(node, errors)
      allow(dp).to receive(:publisher_oasis).and_return([:oasis])
      allow(dp).to receive(:parse_authorizer).and_return([])
      allow(dp).to receive(:parse_editorialgroup_contributor).and_return([])
      allow(dp).to receive(:parse_chairs).and_return([])
      allow(dp).to receive(:parse_editors).and_return([])
      dp.parse_contributor
      expect(errors[:contributor]).to be false
    end

    it "sets @errors[:editors] to false via parse_editors_from_text" do
      html = <<~HTML
        <details>
          <summary><div><h2>Title</h2></div></summary>
          <div><div><div class="standard__grid--cite-as">
            <p><em>Edited by John Doe.</em></p>
          </div></div></div>
        </details>
      HTML
      dp = Relaton::Oasis::DataParser.new(
        Moxml.new.parse_html(html).at_xpath("//details"), errors,
      )
      allow(dp).to receive(:page).and_return(nil)
      dp.send(:parse_editors_from_text)
      expect(errors[:editors]).to be false
    end

    it "keeps @errors[:chairs] true when page is nil" do
      dp = Relaton::Oasis::DataParser.new(node, errors)
      allow(dp).to receive(:page).and_return(nil)
      dp.send(:parse_chairs)
      expect(errors[:chairs]).to be true
    end

    it "keeps @errors[:editors] true when page is nil and no text" do
      dp = Relaton::Oasis::DataParser.new(node, errors)
      allow(dp).to receive(:page).and_return(nil)
      dp.send(:parse_editors)
      expect(errors[:editors]).to be true
    end

    it "sets @errors[:docid] to false on success" do
      dp = Relaton::Oasis::DataParser.new(node, errors)
      dp.parse_docid
      expect(errors[:docid]).to be false
    end

    it "sets @errors[:doctype] to false on success" do
      dp = Relaton::Oasis::DataParser.new(node, errors)
      dp.parse_doctype
      expect(errors[:doctype]).to be false
    end

    it "sets @errors[:technology_area] true when no areas" do
      test_obj = Object.new
      test_obj.instance_variable_set(:@errors, errors)
      test_obj.extend Relaton::Oasis::DataParserUtils
      test_obj.send(:parse_technology_area, node)
      expect(errors[:technology_area]).to be true
    end

    it "sets @errors[:technology_area] to false on success" do
      html = <<~HTML
        <details>
          <summary><div><div>
            <ul class="technology-areas__list">
              <li><a href="#">Cloud</a></li>
            </ul>
          </div><h2>Title</h2></div></summary>
        </details>
      HTML
      n = Moxml.new.parse_html(html).at_xpath("//details")
      test_obj = Object.new
      test_obj.instance_variable_set(:@errors, errors)
      test_obj.extend Relaton::Oasis::DataParserUtils
      test_obj.send(:parse_technology_area, n)
      expect(errors[:technology_area]).to be false
    end
  end

  describe "#retry_page" do
    it "returns page on success" do
      page = double("page")
      expect(parser).to receive(:sleep).with(1)
      expect(agent).to receive(:get).with(url).and_return(page)

      result = parser.send(:retry_page, url, agent)
      expect(result).to eq page
    end

    it "retries on timeout and returns page" do
      page = double("page")
      expect(parser).to receive(:sleep).with(1).exactly(2).times
      expect(agent).to receive(:get).with(url).once
        .and_raise(Errno::ETIMEDOUT)
      expect(agent).to receive(:get).with(url).once.and_return(page)

      result = parser.send(:retry_page, url, agent, 2)
      expect(result).to eq page
    end

    it "returns nil after exhausting retries" do
      expect(parser).to receive(:sleep).with(1).exactly(3).times
      expect(agent).to receive(:get).with(url).exactly(3).times
        .and_raise(Net::OpenTimeout)
      expect(Relaton::Oasis::Util).to receive(:error)
        .with(/Failed to get page/)

      result = parser.send(:retry_page, url, agent)
      expect(result).to be_nil
    end
  end

  describe "#parse_editors" do
    it "returns every editor, the first one included" do
      html = <<~HTML
        <html><body>
          <p>Editor(s):</p>
          <p class="Contributor">William Cox</p>
          <p class="Contributor">Hal Lockhart</p>
          <p class="Title">EMIX</p>
        </body></html>
      HTML
      dp = Relaton::Oasis::DataParser.new(node)
      allow(dp).to receive(:page).and_return(Moxml.new.parse_html(html))
      surnames = dp.send(:parse_editors).map do |editor|
        editor.person.name.surname.content
      end
      expect(surnames).to eq %w[Cox Lockhart]
    end

    it "skips contributor paragraphs whose text is a URI" do
      html = <<~HTML
        <html><body>
          <p>Editor(s):</p>
          <p class="Contributor">William Cox</p>
          <p class="Contributor">http://docs.oasis-open.org/ns/emix/2011/06/power/resource</p>
          <p class="Title">EMIX</p>
        </body></html>
      HTML
      dp = Relaton::Oasis::DataParser.new(node)
      allow(dp).to receive(:page).and_return(Moxml.new.parse_html(html))
      result = dp.send(:parse_editors)
      expect(result.size).to eq 1
      expect(result.first.person.name.forename.first.content).to eq "William"
    end

    it "skips contributor paragraphs that start with a bullet" do
      html = <<~HTML
        <html><body>
          <p>Editor(s):</p>
          <p class="Contributor">Hal Lockhart</p>
          <p class="Contributor">·         eXtensible Access Control Markup Language</p>
          <p class="Title">XACML</p>
        </body></html>
      HTML
      dp = Relaton::Oasis::DataParser.new(node)
      allow(dp).to receive(:page).and_return(Moxml.new.parse_html(html))
      result = dp.send(:parse_editors)
      expect(result.size).to eq 1
      expect(result.first.person.name.forename.first.content).to eq "Hal"
    end

    it "includes ligature text adjacent to a Cloudflare-obfuscated email" do
      # Cloudflare's email scanner leaves non-ASCII characters (here the Latin
      # "fl" ligature U+FB02) outside the data-cfemail span; the span only
      # encodes the ASCII tail "orian.mueller02@sap.com".
      html = <<~HTML
        <html><body>
          <p>Editor(s):</p>
          <p class="Contributor">Florian M&uuml;ller (<a href="/cdn-cgi/l/email-protection#56303a39">&#64258;<span class="__cf_email__" data-cfemail="026d706b636c2c6f77676e6e67703230427163722c616d6f">[email&#160;protected]</span></a>), <a href="http://www.sap.com/">SAP</a></p>
          <p class="Title">CMIS</p>
        </body></html>
      HTML
      dp = Relaton::Oasis::DataParser.new(node)
      allow(dp).to receive(:page).and_return(Moxml.new.parse_html(html))
      result = dp.send(:parse_editors)
      expect(result.size).to eq 1
      expect(result.first.person.email).to eq ["florian.mueller02@sap.com"]
    end
  end

  describe "contributors of a page" do
    def parser_of(html)
      described = Relaton::Oasis::DataParser.new(node)
      allow(described).to receive(:page)
        .and_return(Moxml.new.parse_html(html))
      described
    end

    def full_names(contributors)
      contributors.map do |contributor|
        name = contributor.person.name
        "#{name.forename.first.content} #{name.surname.content}"
      end
    end

    context "when one paragraph has the label and all the persons" do
      let(:errata) do
        parser_of(File.read("fixtures/opendocument-errata-contributors.html",
                            encoding: "UTF-8"))
      end
      let(:genericode) do
        parser_of(File.read("fixtures/genericode-contributors.html",
                            encoding: "UTF-8"))
      end

      it "reads the chairs from the lines of the paragraph" do
        chairs = errata.parse_chairs
        expect(full_names(chairs)).to eq ["Patrick Durusau", "Svante Schubert"]
        expect(chairs.map { |chair| chair.person.email }).to eq(
          [["patrick@durusau.net"], ["svante.schubert@gmail.com"]],
        )
        descriptions = chairs.map { |c| c.role[0].description[0].content }
        expect(descriptions).to eq %w[Chair Chair]
      end

      it "reads the editors from the lines of the paragraph" do
        editors = errata.parse_editors
        expect(full_names(editors)).to eq(
          ["Francis Cave", "Patrick Durusau", "Svante Schubert",
           "Michael Stahl"],
        )
        expect(editors.last.person.email).to eq ["michael.stahl@allotropia.de"]
        expect(editors.flat_map { |e| e.role[0].description.to_a }).to be_empty
      end

      it "reads a chair when the label is a span" do
        expect(full_names(genericode.parse_chairs)).to eq ["Andrea Caccia"]
      end

      it "reads the affiliation link of an editor" do
        editors = genericode.parse_editors
        expect(editors.size).to eq 1
        expect(editors[0].person.email).to eq ["gkholman@CraneSoftwrights.com"]
        organization = editors[0].person.affiliation[0].organization
        expect(organization.name[0].content).to eq "Crane Softwrights Ltd."
      end
    end

    context "when each person has a paragraph" do
      it "ends the chairs at the next label" do
        parser = parser_of(<<~HTML)
          <html><body>
            <p>Chairs:</p>
            <p>William Cox</p>
            <p>Editors:</p>
            <p>Hal Lockhart</p>
            <p>Related work:</p>
            <p>This prose is not a person</p>
            <p>Editor: Hal Lockhart</p>
          </body></html>
        HTML
        expect(full_names(parser.parse_chairs)).to eq ["William Cox"]
      end

      it "does not read a revision note as the editors" do
        parser = parser_of(<<~HTML)
          <html><body>
            <p>Editors:</p>
            <p class="Contributor">Hal Lockhart</p>
            <p class="Title">TOSCA</p>
            <p>Editorial changes:<br>Formatting corrections</p>
          </body></html>
        HTML
        expect(full_names(parser.parse_editors)).to eq ["Hal Lockhart"]
      end

      it "ignores a line break after the label" do
        parser = parser_of(<<~HTML)
          <html><body>
            <p>Chair:<br>&nbsp;</p>
            <p>William Cox</p>
            <p>Editor:<br></p>
            <p class="Contributor">Hal Lockhart</p>
            <p class="Title">EMIX</p>
          </body></html>
        HTML
        expect(full_names(parser.parse_chairs)).to eq ["William Cox"]
        expect(full_names(parser.parse_editors)).to eq ["Hal Lockhart"]
      end
    end
  end

  describe "editors of the citation text" do
    def editor_names(citation, page: nil)
      parser = Relaton::Oasis::DataParser.new(node)
      allow(parser).to receive_messages(text: citation, page: page)
      parser.parse_editors.map do |editor|
        name = editor.person.name
        [name.forename[0].content, name.surname&.content]
      end
    end

    it "uses the citation text when the page has no editors" do
      page = Moxml.new.parse_html("<html><body><p>Text</p></body></html>")
      expect(editor_names("Edited by David Kemp. 1 May 2020.", page: page))
        .to eq [%w[David Kemp]]
    end

    it "does not end the list at an initial" do
      citation = "Edited by Rusty Russell, Michael S. Tsirkin, and " \
                 "G. Ken Holman. 03 March 2016. OASIS Standard."
      expect(editor_names(citation)).to eq(
        [%w[Rusty Russell], ["Michael S.", "Tsirkin"], ["G. Ken", "Holman"]],
      )
    end

    it "separates names at a comma with no space" do
      expect(editor_names("Edited by Airat Sadreev,Troy Jacobson. 2 May 2013."))
        .to eq [%w[Airat Sadreev], %w[Troy Jacobson]]
    end

    it "ignores a date and a placeholder" do
      expect(editor_names("Edited by Don Sheppard, 23 May 2025. OASIS."))
        .to eq [%w[Don Sheppard]]
      expect(editor_names("Edited by None. 23 May 2025.")).to eq []
    end
  end

  describe "#create_person" do
    {
      "William Cox" => %w[William Cox],
      "William\u00a0Cox" => %w[William Cox],
      "William T. Cox" => ["William T.", "Cox"],
      "Pim van der Eijk" => ["Pim", "van der Eijk"],
      "Ernst Jan van Nigtevecht" => ["Ernst Jan", "van Nigtevecht"],
      "Chad La Joie" => ["Chad", "La Joie"],
      "Hal Lockhart, Oracle <hal@example.com>" => %w[Hal Lockhart],
      "Hal Lockhart <hal@example.com>" => %w[Hal Lockhart],
      "Norman Walsh et al" => %w[Norman Walsh],
      "Norman Walsh et al. ".gsub(" ", " " * 200) => %w[Norman Walsh],
      "Sting" => ["Sting", nil],
    }.each do |text, (forename, surname)|
      it "reads the name of #{text.inspect}" do
        name = parser.create_person(text).name
        expect(name.forename[0].content).to eq forename
        expect(name.surname&.content).to eq surname
      end
    end
  end

  describe "#create_contribution_info" do
    def contribution(text)
      line = described_class::ParagraphLine.new(text, [])
      parser.create_contribution_info(line, "editor")
    end

    [
      "None",
      "Not Applicable",
      "xri://$res",
      "xri://$xrd*($v*2.0)",
      "This prose specification is one component of a\nWork Product",
    ].each do |text|
      it "ignores #{text.inspect}, which is not a person" do
        expect(contribution(text)).to be_nil
      end
    end

    [
      "Pim van der Eijk",
      "RL \"Bob\" Morgan",
      "Jad El-khoury",
      "Chad La Joie, itumi",
      "Hal Lockhart, Oracle <hal@example.com>",
      "Saikat Saha (saikat@example.com), an affiliation",
    ].each do |text|
      it "reads the person #{text.inspect}" do
        expect(contribution(text).person).to be_a Relaton::Bib::Person
      end
    end
  end

  describe "#parse_doctype" do
    def parser_with_text(cite_text)
      html = <<~HTML
        <details>
          <summary><div><h2>Title</h2></div></summary>
          <div><div><div class="standard__grid--cite-as">
            <p><em>#{cite_text}</em></p>
          </div></div></div>
        </details>
      HTML
      details = Moxml.new.parse_html(html).at_xpath("//details")
      Relaton::Oasis::DataParser.new(details)
    end

    it "returns 'specification' for Committee Specification" do
      dp = parser_with_text("OASIS Committee Specification 01")
      expect(dp.parse_doctype.content).to eq "specification"
    end

    it "returns 'specification' for Project Specification" do
      dp = parser_with_text("OASIS Project Specification 01")
      expect(dp.parse_doctype.content).to eq "specification"
    end

    it "returns 'memorandum' for Technical Memorandum" do
      dp = parser_with_text("Technical Memorandum")
      expect(dp.parse_doctype.content).to eq "memorandum"
    end

    it "returns 'resolution' for Technical Resolution" do
      dp = parser_with_text("Technical Resolution")
      expect(dp.parse_doctype.content).to eq "resolution"
    end

    it "returns 'standard' by default" do
      dp = parser_with_text("Some other text")
      expect(dp.parse_doctype.content).to eq "standard"
    end

    it "returns 'standard' when text is nil" do
      dp = Relaton::Oasis::DataParser.new(node)
      expect(dp.parse_doctype.content).to eq "standard"
    end
  end

  describe "#parse_docid" do
    let(:errors) { Hash.new(true) }

    def parser_for(title)
      html = "<details><summary><div><h2>#{title}</h2></div></summary></details>"
      details = Moxml.new.parse_html(html).at_xpath("//details")
      Relaton::Oasis::DataParser.new(details, errors)
    end

    it "builds a pubid-backed docidentifier" do
      docid = parser_for("Advanced Message Queuing Protocol (AMQP) Version 1.0")
        .parse_docid
      expect(docid[0]).to be_a Relaton::Oasis::Docidentifier
      expect(docid[0].pubid).to be_a Pubid::Oasis::Identifiers::Standard
    end

    it "records nothing when the id parses" do
      parser_for("Advanced Message Queuing Protocol (AMQP) Version 1.0")
        .parse_docid
      expect(errors.keys).to eq [:docnumber, :docid]
    end

    it "records an unparseable id under its own key" do
      parser = parser_for("Some Title")
      allow(parser).to receive(:parse_docnumber).and_return("")
      parser.parse_docid
      expect(errors["OASIS "]).to eq(
        "Unparseable primary id `OASIS ` was not indexed",
      )
    end

    it "keeps the docidentifier so the document is still written" do
      parser = parser_for("Some Title")
      allow(parser).to receive(:parse_docnumber).and_return("")
      docid = parser.parse_docid
      expect(docid[0].content).to eq "OASIS "
      expect(docid[0].pubid).to be_nil
    end
  end
end
