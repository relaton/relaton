# frozen_string_literal: true

require "open3"
require "relaton/core/escape"
require "relaton/core/escape/html_entity_names"

RSpec.describe Relaton::Core::Escape do
  describe ".escape" do
    it "leaves unreserved characters and turns a space into +" do
      expect(described_class.escape("A-Za-z0-9_.-~ a")).to eq "A-Za-z0-9_.-~+a"
    end

    it "percent-encodes reserved characters" do
      expect(described_class.escape("a/b?c=1&d=2")).to eq "a%2Fb%3Fc%3D1%26d%3D2"
    end

    it "encodes a non-ASCII string byte by byte" do
      expect(described_class.escape("café")).to eq "caf%C3%A9"
    end

    it "treats nil as an empty string" do
      expect(described_class.escape(nil)).to eq ""
    end
  end

  describe ".unescape" do
    it "turns + into a space and decodes %XX" do
      expect(described_class.unescape("a+b%20c%2Fd")).to eq "a b c/d"
    end

    it "keeps a decoded plus sign (%2B) as +" do
      expect(described_class.unescape("a%2Bb")).to eq "a+b"
    end

    it "decodes UTF-8 bytes to the string's own encoding" do
      out = described_class.unescape("caf%C3%A9")
      expect(out).to eq "café"
      expect(out.encoding).to eq Encoding::UTF_8
    end

    it "leaves a malformed escape as it is" do
      expect(described_class.unescape("100% %zz")).to eq "100% %zz"
    end

    it "round-trips .escape" do
      text = "café / x?y=1&z=2~*"
      expect(described_class.unescape(described_class.escape(text))).to eq text
    end
  end

  describe ".escape_html" do
    it "escapes the five HTML characters" do
      expect(described_class.escape_html(%{<a href="x">Tom & Jerry's</a>}))
        .to eq "&lt;a href=&quot;x&quot;&gt;Tom &amp; Jerry&#39;s&lt;/a&gt;"
    end

    it "treats nil as an empty string" do
      expect(described_class.escape_html(nil)).to eq ""
    end
  end

  describe ".unescape_html" do
    it "expands the named entities and numeric references" do
      expect(described_class.unescape_html(
               "&lt;b&gt; &amp; &quot;q&quot; &apos;s&apos; &#39;x&#39; &#x27;y&#x27;",
             )).to eq %{<b> & "q" 's' 'x' 'y'}
    end

    it "leaves an entity it does not know alone" do
      expect(described_class.unescape_html("&nbsp;&mdash;")).to eq "&nbsp;&mdash;"
    end

    it "round-trips .escape_html" do
      text = %{<p class="a">&amp; 'x'</p>}
      expect(described_class.unescape_html(described_class.escape_html(text))).to eq text
    end
  end

  describe ".decode_html_entity_names" do
    it "decodes HTML entity names to characters" do
      text = "&ldquo;WiMAX&trade;&rdquo; &reg; &Eacute;&frac12;"
      expect(described_class.decode_html_entity_names(text))
        .to eq "\u201CWiMAX\u2122\u201D \u00AE \u00C9\u00BD"
    end

    it "keeps the five XML predefined entities" do
      text = "&amp; &lt; &gt; &quot; &apos;"
      expect(described_class.decode_html_entity_names(text)).to eq text
    end

    it "keeps numeric character references" do
      text = "&#8482; &#x2122; &#X2122;"
      expect(described_class.decode_html_entity_names(text)).to eq text
    end

    it "keeps unknown names, a bare ampersand and an unterminated name" do
      text = "&bogus; AT&T R & D &trade &TRADE; &;"
      expect(described_class.decode_html_entity_names(text)).to eq text
    end

    it "does not decode a name behind an escaped ampersand" do
      text = "&amp;trade;"
      expect(described_class.decode_html_entity_names(text)).to eq text
    end

    it "treats nil as an empty string" do
      expect(described_class.decode_html_entity_names(nil)).to eq ""
    end

    it "decodes in a non-main Ractor that is the first to use the table",
       if: RUBY_ENGINE == "ruby" && defined?(Ractor) && !Gem.win_platform? do
      script = <<~RUBY
        $LOAD_PATH.replace(#{$LOAD_PATH.inspect})
        require "relaton/core/escape/html_entity_names"
        worker = Ractor.new do
          Relaton::Core::Escape.decode_html_entity_names("&trade; &amp;")
        end
        print (worker.respond_to?(:value) ? worker.value : worker.take).dump
      RUBY
      out, = Open3.capture2e(RbConfig.ruby, "-e", script)
      expect(out).to end_with '"\\u2122 &amp;"'
    end
  end
end
