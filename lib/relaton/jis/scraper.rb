# encoding: UTF-8
# frozen_string_literal: true

require_relative "../shareable"

module Relaton
  module Jis
    class Scraper
      ATTRS = %i[
        title source abstract docidentifier docnumber date type language script
        status contributor structuredidentifier ext
      ].freeze

      LANGS = Relaton::Shareable.deep_freeze({ "和文" => { lang: "ja", script: "Jpan" },
                "英訳" => { lang: "en", script: "Latn" } })

      DATETYPES = { "発行年月日" => "issued", "確認年月日" => "confirmed" }.freeze
      STATUSES = { "有効" => "valid", "廃止" => "withdrawn" }.freeze

      # WES (Japan Welding Engineering Society) standards are sold on the same
      # site and kept in the JIS flavor (relaton-jis#18). Their pages name no
      # drafting body, so JWES is the author and publisher.
      JWES_NAMES = { "ja" => "一般社団法人日本溶接協会",
                     "en" => "Japan Welding Engineering Society" }.freeze

      def initialize(url, errors = {})
        @url = url
        @agent = Relaton::Core::HttpAgent.new
        @errors = errors
      end

      def fetch # rubocop:disable Metrics/MethodLength
        @doc = @agent.get(@url).at_xpath "//div[@id='main']/section"
        contributors = fetch_contributor
        eg_contributor = fetch_editorialgroup_contributor
        contributors << eg_contributor if eg_contributor
        attrs = ATTRS.to_h { |attr| [attr, send("fetch_#{attr}")] }
        attrs[:contributor] = contributors
        ItemData.new(**attrs)
      end

      def fetch_title
        result = { "ja" => "Jpan", "en" => "Latn" }.map.with_index do |(lang, script), i|
          content = @doc.at_xpath("./h2/text()[#{i + 2}]").text.strip
          Bib::Title.new content: content, language: lang, script: script
        end
        @errors[:title] &&= result.empty?
        result
      end

      def fetch_source # rubocop:disable Metrics/MethodLength
        src = Bib::Uri.new content: @url, type: "src"
        uri = URI @url
        domain = "#{uri.scheme}://#{uri.host}"
        xpath = "./dl/dt[.='プレビュー']/following-sibling::dd[1]/a"
        result = @doc.xpath(xpath).reduce([src]) do |mem, node|
          href = "#{domain}#{node[:href]}"
          mem << Bib::Uri.new(content: href, type: "pdf")
        end
        @errors[:source] &&= result.empty?
        result
      end

      def fetch_abstract
        result = @doc.xpath("//div[@id='honbun']").map do |node|
          Bib::Abstract.new(
            content: node.text.strip,
            language: "ja", script: "Jpan"
          )
        end
        @errors[:abstract] &&= result.empty?
        result
      end

      def fetch_docidentifier
        docid = document_id
        @errors[:docidentifier] &&= docid.nil? || docid.empty?
        return [] if docid.nil? || docid.empty?

        [Docidentifier.new(
          content: docid, type: id_type, primary: true,
        )]
      end

      # The series letter and the number: `JIS X 0208:1997` -> `X0208`,
      # `TR Z 0010:2008` -> `Z0010`. A WES id has no series letter:
      # `WES TR 2032:2024` -> `2032`.
      def fetch_docnumber
        match = document_id&.match(
          /^(?:JIS\s)?(?:WES\s)?(?:T[RS]\s)?(?:([A-Z])\s?)?(\d+)/,
        )
        @errors[:docnumber] &&= match.nil?
        return unless match

        "#{match[1]}#{match[2]}"
      end

      def document_id
        @document_id ||= @doc.at_xpath("./h2/text()[1]")&.text&.strip
      end

      def wes?
        document_id.to_s.start_with? "WES "
      end

      # The docidentifier and structuredidentifier type.
      def id_type
        wes? ? "WES" : "JIS"
      end

      def fetch_date
        result = DATETYPES.each_with_object([]) do |(key, type), a|
          node = @doc.at_xpath("./div/div/div/p/text()[contains(.,'#{key}')]")
          next unless node

          at = node.text.match(/\d{4}-\d{2}-\d{2}/).to_s
          next if at.empty?

          a << Bib::Date.new(type: type, at: at)
        end
        @errors[:date] &&= result.empty?
        result
      end

      def fetch_type
        "standard"
      end

      def fetch_language
        langs_scripts.map { |l| l[:lang] }
      end

      def fetch_script
        langs_scripts.map { |l| l[:script] }
      end

      def langs_scripts # rubocop:disable Metrics/MethodLength
        @langs_scripts ||= begin
          result = LANGS.each_with_object([]) do |(key, lang), a|
            l = @doc.at_xpath(
              "./div/div/div[@class='blockContentFile']/div/div/p[1]" \
              "/span[contains(.,'#{key}')]/following-sibling::span",
            )
            next if l.nil? || l.text.strip == "-"

            a << lang
          end
          @errors[:language] &&= result.empty?
          result
        end
      end

      def fetch_status
        xpath = "./div/div/div/p/text()[contains(.,'状態')]" \
                "/following-sibling::span"
        st = @doc.at_xpath(xpath)
        status_val = STATUSES[st&.text&.strip]
        @errors[:status] &&= status_val.nil?
        return unless status_val

        stage = Bib::Status::Stage.new(content: status_val)
        Bib::Status.new(stage: stage)
      end

      # The JIS grammar requires a doctype and has no WES value, so a WES
      # record takes the JIS value of its form (`WES TR`/`WES TS` match the
      # TR/TS rules).
      def fetch_doctype # rubocop:disable Metrics/CyclomaticComplexity
        type = case document_id
               when %r{^WES\s\d[^/]*/AMENDMENT} then "amendment"
               when /^WES\s\d/ then "japanese-industrial-standard"
               when /JIS\s[A-Z]\s[\w-]+:\d{4}\/AMENDMENT/ then "amendment"
               when /JIS\s[A-Z]\s[\w-]+/ then "japanese-industrial-standard"
               when /TR[\s\/][\w-]+/ then "technical-report"
               when /TS[\s\/][\w-]+/ then "technical-specification"
               end
        @errors[:doctype] &&= type.nil?
        return unless type

        Doctype.new content: type
      end

      def fetch_ics
        td = @doc.at_xpath("./table//tr[th[.='ICS']]/td")
        @errors[:ics] &&= td.nil?
        return [] unless td

        td.text.strip.split.map { |code| Bib::ICS.new code: code }
      end

      def fetch_contributor
        return jwes_contributors if wes?

        authorizer = create_contrib(
          "一般財団法人　日本規格協会", "authorizer"
        )
        xpath = "./table//tr[th[.='原案作成団体']]/td"
        result = @doc.xpath(xpath).reduce([authorizer]) do |a, node|
          a << create_contrib(node.text.strip, "author")
          a << create_contrib(node.text.strip, "publisher")
        end
        @errors[:contributor] &&= result.empty?
        result
      end

      def jwes_contributors
        tls = Bib::TypedLocalizedString
        scripts = { "ja" => "Jpan", "en" => "Latn" }
        %w[author publisher].map do |role|
          name = JWES_NAMES.map do |lang, content|
            tls.new content: content, language: lang, script: scripts[lang]
          end
          org = Bib::Organization.new name: name
          Bib::Contributor.new(
            organization: org, role: [Bib::Contributor::Role.new(type: role)],
          )
        end
      end

      def create_contrib(name, role)
        org = Bib::Organization.new name: create_orgname(name)
        role_obj = Bib::Contributor::Role.new(type: role)
        Bib::Contributor.new organization: org, role: [role_obj]
      end

      def create_orgname(name)
        tls = Bib::TypedLocalizedString
        orgname = [tls.new(content: name, language: "ja", script: "Jpan")]
        if name.include?("日本規格協会")
          orgname << tls.new(
            content: "Japanese Industrial Standards",
            language: "en", script: "Latn"
          )
        end
        orgname
      end

      def fetch_editorialgroup_contributor # rubocop:disable Metrics/MethodLength
        node = @doc.at_xpath("./table//tr[th[.='原案作成団体']]/td")
        # A WES page names no drafting body (see JWES_NAMES).
        @errors[:editorialgroup] &&= node.nil? unless wes?
        return unless node

        subdivision = Bib::Subdivision.new(
          type: "technical-committee",
          name: [Bib::TypedLocalizedString.new(content: node.text.strip)],
        )
        desc = Bib::LocalizedMarkedUpString.new(content: "committee")
        role = Bib::Contributor::Role.new(
          type: "author", description: [desc],
        )
        org = Bib::Organization.new(
          name: [], subdivision: [subdivision],
        )
        Bib::Contributor.new(role: [role], organization: org)
      end

      def fetch_structuredidentifier
        StructuredIdentifier.new(
          project_number: Iso::ProjectNumber.new(content: fetch_docnumber),
          type: id_type,
        )
      end

      def fetch_ext
        Ext.new(
          doctype: fetch_doctype,
          flavor: "jis",
          ics: fetch_ics,
          structuredidentifier: fetch_structuredidentifier,
        )
      end
    end
  end
end
