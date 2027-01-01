require "date"
require "tmpdir"
require "shellwords"
require "pubid"
require_relative "util"
require_relative "relaton_file"
require_relative "xml_convertor"
require_relative "yaml_convertor"
require_relative "data_fetcher"
require_relative "index_site_generator"
require_relative "subcommand_collection"
require_relative "subcommand_db"
require "fcntl"

module Relaton
  module Cli
    class Command < Thor
      include Relaton::Cli
      class_before :relaton_config
      class_option :verbose, aliases: :v, type: :boolean, desc: "Output warnings"

      # Exit non-zero when Thor itself rejects an invocation (unknown argument,
      # wrong arity, a raised Thor::Error). Thor's legacy default is to print the
      # error and exit **0**, which in CI reads as success: a caller passing a
      # removed flag would write no site at all and still go green. The Pages
      # deploy in relaton/support runs unattended across ~29 data repos, so a
      # silent green there publishes an empty index nobody notices.
      def self.exit_on_failure?
        true
      end

      desc "version", "Show Relaton version"

      def version
        Relaton::Cli.version
      end

      desc "types", "List the supported flavors (--type values of relaton fetch)"

      def types
        puts registered_types.sort.join(", ")
      end

      desc "fetch CODE...", "Fetch Relaton XML for Standard identifier CODE " \
                            "(several codes are fetched in one API batch)"
      option :type, aliases: :t,
                    desc: "Type of standard to get bibliographic entry for"
      option :format, aliases: :f,
                      desc: "Output format (xml, yaml, json, bibtex). Default xml."
      option :year, aliases: :y, type: :numeric, desc: "Year the standard was published"
      option :"all-parts", type: :boolean, desc: "Fetch all parts"
      option :"keep-year", type: :boolean,
                           desc: "Undated reference should return actual reference with year"
      option :retries, aliases: :r, type: :numeric,
                       desc: "Number of network retries. Default 1."
      option :"no-cache", type: :boolean, desc: "Ignore cache"
      option :"publication-date-before",
        desc: "Fetch only documents published before the specified date " \
          "(e.g. 2008, 2008-02, or 2008-02-02)"
      option :"publication-date-after",
        desc: "Fetch only documents published after the specified date " \
          "(e.g. 2002, 2002-01, or 2002-01-01)"
      option :api, type: :boolean, desc: Relaton::Cli::API_OPTION_DESC

      def fetch(*codes)
        api_was = apply_api_option options
        raise Thor::Error, "fetch requires at least one CODE" if codes.empty?

        if codes.size > 1
          fetch_many_documents codes
        else
          io = IO.new($stdout.fcntl(::Fcntl::F_DUPFD), mode: "w:UTF-8")
          io.puts(fetch_document(codes.first, options) || supported_type_message)
        end
      ensure
        restore_api_option api_was
      end

      desc "Metanorma-XML-File / Directory Relaton-XML-Directory",
           "Export Relaton XML from a Metanorma XML file / directory"
      option :extension, aliases: :x, default: "rxl", desc: "File extension of Relaton XML files, " \
                                                            "defaults to 'rxl'"

      def extract(source_dir, outdir)
        Relaton::Cli::RelatonFile.extract(source_dir, outdir, options)
      end

      desc "concatenate SOURCE-DIR COLLECTION-FILE",
           "Concatenate entries in DIRECTORY (containing Relaton-XML or YAML) into a Relaton Collection"
      option :title, aliases: :t,  desc: "Title of resulting Relaton collection"
      option :organization, aliases: :g, desc: "Organization owner of Relaton collection"
      option :extension, aliases: :x, desc: "File extension of destination " \
                                            "Relaton file, defaults to 'rxl'"

      def concatenate(source_dir, outfile)
        Relaton::Cli::RelatonFile.concatenate(source_dir, outfile, options)
      end

      desc "split Relaton-Collection-File Relaton-XML-Directory",
           "Split a Relaton Collection into multiple files"
      option :extension, aliases: :x, default: "rxl", desc: "File extension of Relaton XML files, " \
                                                            "defaults to 'rxl'"

      def split(source, outdir)
        Relaton::Cli::RelatonFile.split(source, outdir, options)
      end

      desc "yaml2xml YAML", "Convert Relaton YAML into Relaton Collection XML " \
                            "or separate files"
      option :extension, aliases: :x, default: "rxl", desc: "File extension of Relaton XML files, " \
                                                            "defaults to 'rxl'"
      option :prefix, aliases: :p, desc: "Filename prefix of individual " \
                                         "Relaton XML files, defaults to empty"
      option :outdir, aliases: :o, desc: "Output to the specified directory " \
                                         "with individual Relaton Bibdata XML files"
      option :require, aliases: :r, type: :array, desc: "Require LIBRARY " \
                                                        "prior to execution"
      option :overwrite, aliases: :f, type: :boolean, default: false,
                         desc: "Overwrite the existing file"

      def yaml2xml(filename)
        Relaton::Cli::YAMLConvertor.to_xml(filename, options)
      end

      desc "xml2yaml XML", "Convert Relaton XML into Relaton Bibdata / " \
                           "Bibcollection YAML (and separate files)"
      option :extension, aliases: :x, default: "yaml", desc: "File extension of Relaton YAML files, " \
                                                             "defaults to 'yaml'"
      option :prefix, aliases: :p, desc: "Filename prefix of Relaton XML " \
                                         "files, defaults to empty"
      option :outdir, aliases: :o, desc: "Output to the specified directory " \
                                         "with individual Relaton Bibdata YAML files"
      option :require, aliases: :r, type: :array, desc: "Require LIBRARY " \
                                                        "prior to execution"
      option :overwrite, aliases: :f, type: :boolean, default: false,
                         desc: "Overwrite the existing file"

      def xml2yaml(filename)
        Relaton::Cli::XMLConvertor.to_yaml(filename, options)
      end

      desc "xml2html RELATON-INDEX-XML", "Convert Relaton Collection XML into HTML"
      option :stylesheet, aliases: :s, desc: "Stylesheet file path for " \
                                             "rendering HTML index"
      option :templatedir, aliases: :t, desc: "Liquid template directory for " \
                                              "rendering Relaton items and collection"
      option :overwrite, aliases: :f, type: :boolean, default: false,
                         desc: "Overwrite the existing file"
      option :context, aliases: :c,
                       desc: "YAML or JSON file whose contents merge into " \
                             "the Liquid template context; the renderer's " \
                             "own keys cannot be overridden"

      def xml2html(file, style = nil, template = nil)
        Relaton::Cli::XMLConvertor.to_html(file, style, template,
                                           options[:context])
      end

      desc "yaml2html RELATON-INDEX-YAML", "Concatenate Relaton Collection " \
                                           "YAML into HTML"
      option :stylesheet, aliases: :s, desc: "Stylesheet file path for " \
                                             "rendering HTML index"
      option :templatedir, aliases: :t, desc: "Liquid template directory for " \
                                              "rendering Relaton items and collection"
      option :overwrite, aliases: :f, type: :boolean, default: false,
                         desc: "Overwrite the existing file"
      option :context, aliases: :c,
                       desc: "YAML or JSON file whose contents merge into " \
                             "the Liquid template context; the renderer's " \
                             "own keys cannot be overridden"

      def yaml2html(file, style = nil, template = nil)
        Relaton::Cli::YAMLConvertor.to_html(file, style, template,
                                            options[:context])
      end

      desc "index [DATA-DIR]",
           "Build a browsable HTML index site from a folder of Relaton YAML docs (default ./data)"
      option :output, aliases: :o, default: "_site",
                      desc: "Output directory for the generated site"
      option :flavor,
             desc: "Build from relaton/relaton-data-<flavor> (shallow-cloned) instead of a local folder"
      option :repo,
             desc: "Build from a GitHub repo ORG/NAME (shallow-cloned) instead of a local folder"
      option :branch, desc: "Branch to clone when --flavor/--repo is used"
      option :title, aliases: :t, desc: "Index page title"
      option :description,
             desc: "Index page description (<meta name=\"description\"> and the header subtitle)"
      option :favicon,
             desc: "Favicon href for <link rel=\"icon\">, used verbatim (a relative " \
                   "path must be placed in the deployed site by the caller)"
      option :"base-url",
             desc: "Base URL for raw YAML links (defaults to the raw GitHub URL when cloning)"
      option :"shard-size", type: :numeric, default: 5000,
                            desc: "Summary records per search-NNNN.json shard"
      option :"detail-shard-size", type: :numeric, default: 500,
                                   desc: "Detail records per detail-NNNN.json shard"
      option :detail, type: :boolean, default: true,
                      desc: "Emit the detail shards the document panel fetches; --no-detail disables"
      option :static, type: :boolean, default: true,
                      desc: "Also index a sibling static/ folder next to DATA-DIR (auto-detected); --no-static disables"
      option :overwrite, aliases: :f, type: :boolean, default: true,
                         desc: "Overwrite existing output files"
      option :"publish-data", type: :boolean, default: false,
                              desc: "Copy the corpus onto the site so document fetches " \
                                    "share the Pages origin (for repos whose data is " \
                                    "served only from there); --no-publish-data disables"
      option :"pubid-flavor",
             desc: "Flavor whose pubid Identifier parses docids and whose INDEXFILE " \
                   "names the published index (e.g. iso, iho, iec). Required unless " \
                   "--no-machine-index"
      option :"machine-index", type: :boolean, default: true,
                               desc: "Emit the machine-consumable index (index/manifest.json, " \
                                     "index/shard-NNNNN.json and the index-vN monolith); " \
                                     "--no-machine-index builds the human site only"
      option :"index-name",
             desc: "Base name for the published index, overriding the flavor's " \
                   "INDEXFILE (e.g. index-v2). For a corpus that is not a relaton flavor"

      def index(data_dir = nil)
        with_index_source(data_dir) do |dir, default_base_url, default_title|
          Relaton::Cli::IndexSiteGenerator.generate(
            dir,
            output: options[:output],
            shard_size: options[:"shard-size"].to_i,
            detail_shard_size: options[:"detail-shard-size"].to_i,
            detail: options[:detail],
            title: options[:title] || default_title,
            description: options[:description],
            favicon: options[:favicon],
            base_url: options[:"base-url"] || default_base_url,
            static: options[:static],
            overwrite: options[:overwrite],
            publish_data: options[:"publish-data"],
            flavor: options[:"pubid-flavor"],
            machine_index: options[:"machine-index"],
            index_name: options[:"index-name"],
          )
        end
      end

      desc "convert XML", "Convert Relaton XML document"
      option :format, aliases: :f, required: true,
             desc: "Output format (yaml, bibtex, asciibib, citation)"
      # Plain-text citation rendering via relaton-render's CitationStyle
      # instances (relaton-cli#94): the style names a Style YAML, the engine
      # stays style-free.
      option :style, desc: "Citation style for --format citation " \
             "(author-date, apa, chicago, mla, ieee-sa, lncs; a Style YAML path " \
             "also works). Default: author-date"
      option :output, aliases: :o, desc: "Output to the specified file"

      def convert(file) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        item = Relaton::Cli.parse_xml File.read(file, encoding: "UTF-8")
        unless item
          Util.warn "#{file} is not a readable Relaton XML document"
          return
        end

        result = if /yaml|yml/.match?(options[:format])
                   item.to_yaml
                 elsif options[:format] == "citation"
                   # Lazy: the render engine loads on the first citation
                   # request; the yaml/bibtex paths never pay for it. The
                   # facade file both entries resolve through (the
                   # consolidated surface, lib/relaton/render.rb) already
                   # requires iso690 — general is its autoload target.
                   require_relative "../../relaton/render"
                   Relaton::Render::General
                     .new(style: options[:style] || "author-date")
                     .render(item, embedded: true)
                 else item.send "to_#{options[:format]}"
                 end
        ext = case options[:format]
              when "bibtex" then "bib"
              when "asciibib" then "adoc"
              when "citation" then "txt"
              else options[:format]
              end
        output = options[:output] || file.sub(/(?<=\.)[^.]+$/, ext)
        File.write output, result, encoding: "UTF-8"
      end

      desc "fetch-data SOURCE", "Fetch all the documents from a source"
      option :output, aliases: :o, desc: "Output dir. Default: ./data/"
      option :format, aliases: :f, desc: "Output format (yaml, xml, bibxml). Default: yaml"

      def fetch_data(source)
        DataFetcher.fetch source, options
      end

      desc "collection SUBCOMMAND", "Collection manipulations"
      subcommand "collection", SubcommandCollection

      desc "db SUBCOMMAND", "Cache DB manipulation"
      subcommand "db", SubcommandDb

      # --- the Relaton Index API (api.relaton.org) --------------------------

      desc "search QUERY", "Search the Relaton Index (api.relaton.org)"
      option :flavor, desc: "Restrict to one flavor"
      option :doctype, desc: "Restrict to one document type"
      option :status, desc: "Restrict to one status"
      option :year, type: :numeric, desc: "Restrict to one year"
      option :semantic, type: :boolean, desc: "Use the semantic search lane"
      option :limit, type: :numeric, desc: "Page size (1-100)"
      option :cursor, desc: "Continue from a cursor"
      option :all, type: :boolean, desc: "Follow every page"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml, table"
      def search(query)
        api_call do
          params = api_params(options, :flavor, :doctype, :status, :year,
                              :semantic, :limit, :cursor).merge(q: query)
          api_print api_page("v3/search", params), options[:format]
        end
      end

      desc "resolve QUERY",
           "Resolve an identifier string to ranked candidate keys (api.relaton.org)"
      option :flavor, desc: "Parse with this flavor's grammar only"
      option :limit, type: :numeric, desc: "Maximum candidates (1-50, default 10)"
      option :cursor, desc: "Continue from a cursor"
      option :all, type: :boolean, desc: "Follow every page"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml, table"
      def resolve(query)
        api_call do
          params = api_params(options, :flavor, :limit, :cursor).merge(q: query)
          api_print api_page("v3/resolve", params), options[:format]
        end
      end

      desc "documents", "List the Relaton Index documents (api.relaton.org)"
      option :q, desc: "Query filter"
      option :flavor, desc: "Restrict to one flavor"
      option :doctype, desc: "Restrict to one document type"
      option :status, desc: "Restrict to one status"
      option :year, type: :numeric, desc: "Restrict to one year"
      option :limit, type: :numeric, desc: "Page size (1-100)"
      option :cursor, desc: "Continue from a cursor"
      option :all, type: :boolean, desc: "Follow every page"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml, table"
      def documents
        api_call do
          params = api_params(options, :q, :flavor, :doctype, :status, :year,
                              :limit, :cursor)
          api_print api_page("v3/documents", params), options[:format]
        end
      end

      desc "document KEY",
           "Show one document from the Relaton Index (json, yaml or xml)"
      option :flavor, desc: "Select a publisher realization"
      option :format, aliases: :f, default: "json",
                      desc: "Representation: json, yaml, xml (content negotiation)"
      def document(key)
        api_call do
          puts api_client.document(key, format: options[:format],
                                        flavor: options[:flavor])
        end
      end

      desc "facets", "Facet counts of the Relaton Index document set"
      option :q, desc: "Query filter"
      option :flavor, desc: "Restrict to one flavor"
      option :year, type: :numeric, desc: "Restrict to one year"
      option :doctype, desc: "Restrict to one document type"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def facets
        api_call do
          params = api_params(options, :q, :flavor, :year, :doctype)
          api_print api_client.facets(**params), options[:format]
        end
      end

      desc "keys FLAVOR", "List the document keys of a flavor"
      option :limit, type: :numeric, desc: "Page size (1-100)"
      option :cursor, desc: "Continue from a cursor"
      option :all, type: :boolean, desc: "Follow every page"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml, table"
      def keys(flavor)
        api_call do
          params = api_params(options, :limit, :cursor).merge(flavor: flavor)
          api_print api_page("v3/documents/keys", params), options[:format]
        end
      end

      desc "realizations KEY", "Show the realizations of a jointly published work"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def realizations(key)
        api_call { api_print api_client.realizations(key), options[:format] }
      end

      desc "timeline KEY", "Show the edition/status timeline of a document"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def timeline(key)
        api_call { api_print api_client.timeline(key), options[:format] }
      end

      desc "graph KEY", "Show the document-relation graph around KEY"
      option :depth, type: :numeric, desc: "Graph depth"
      option :types, desc: "Comma-separated relation types"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def graph(key)
        api_call do
          params = api_params(options, :depth, :types)
          api_print api_client.graph(key, **params), options[:format]
        end
      end

      desc "chain KEY", "Show the citation chain of a document"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def chain(key)
        api_call { api_print api_client.chain(key), options[:format] }
      end

      desc "cite KEY", "Format a document's record in a citation style"
      option :style, desc: "Citation style"
      option :lang, desc: "Citation language"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def cite(key)
        api_call do
          params = api_params(options, :style, :lang)
          api_print api_client.cite(key: key, **params), options[:format]
        end
      end

      desc "validate [REFERENCES...]", "Validate citations (api.relaton.org)"
      option :text, desc: "Validate a block of citations (one per line)"
      option :style, desc: "Citation style"
      option :lang, desc: "Citation language"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, markdown"
      def validate(*references)
        api_call do
          params = api_params(options, :style, :lang)
          body = api_client.validate(
            references: references.empty? ? nil : references,
            text: options[:text], **params,
            format: options[:format] == "markdown" ? "markdown" : nil,
          )
          if options[:format] == "markdown"
            puts body
          else
            api_print JSON.parse(body), options[:format]
          end
        end
      end

      desc "flavors", "List the flavors covered by the Relaton Index"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def flavors
        api_call { api_print api_client.flavors, options[:format] }
      end

      desc "status", "Show the Relaton Index service status"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def status
        api_call { api_print api_client.status, options[:format] }
      end

      desc "collections [NAME [KEY]]",
           "List the Relaton Index collections; NAME shows a collection's " \
           "manifest, NAME KEY one of its entries"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def collections(name = nil, key = nil)
        api_call do
          if key
            puts api_client.collection_entry(name, key)
          elsif name
            api_print api_client.collection_manifest(name), options[:format]
          else
            api_print api_client.collections, options[:format]
          end
        end
      end

      desc "api PATH", "Call the Relaton Index API directly (e.g. v3/version)"
      option :method, default: "GET", desc: "HTTP method: GET or POST"
      option :data, desc: "JSON body for POST"
      option :format, aliases: :f, default: "json",
                      desc: "Output format: json, yaml"
      def api(path)
        api_call do
          path = path.sub(%r{\A/}, "")
          params = {}
          if path.include?("?")
            path, query = path.split("?", 2)
            params = URI.decode_www_form(query).to_h
          end
          out = if options[:method].to_s.casecmp("post").zero?
                  body = options[:data] ? JSON.parse(options[:data]) : {}
                  api_client.json(path, params, method: :post, body: body)
                else
                  api_client.json(path, params)
                end
          api_print out, options[:format]
        end
      end

      no_commands do
        def api_client
          @api_client ||= Relaton::ApiClient.new
        end

        def api_call
          yield
        rescue Relaton::ApiClient::Error, Relaton::RequestError => e
          raise Thor::Error, e.message
        end

        def api_params(options, *keys)
          keys.each_with_object({}) do |key, out|
            value = options[key]
            out[key] = value unless value.nil?
          end
        end

        # One page of a cursor-paginated list, or every page joined when
        # --all is given.
        def api_page(path, params)
          return api_client.json(path, params) unless options[:all]

          pages = api_client.each_page(path, **params).to_a
          merged = pages.first.dup
          field = %w[items keys candidates].find { |f| merged.key?(f) } || "items"
          merged[field] = pages.flat_map { |page| page[field] || [] }
          merged.delete("next_cursor")
          merged
        end

        def api_print(data, format)
          case format.to_s
          when "yaml", "yml" then puts YAML.dump(data)
          when "table" then puts api_table(data)
          else puts JSON.pretty_generate(data)
          end
        end

        def api_table(data)
          rows = data["items"] || data["keys"] || data["candidates"] || []
          rows = rows.map { |r| r.is_a?(Hash) ? r : { "key" => r.to_s } }
          return "" if rows.empty?

          cols = %w[key flavor docid title year match].select do |c|
            rows.any? { |r| r.key?(c) }
          end
          cells = rows.map { |r| cols.to_h { |c| [c, table_cell(r[c])] } }
          widths = cols.to_h do |c|
            [c, [c.length, *cells.map { |row| row[c].length }].max]
          end
          lines = [cols.map { |c| c.ljust(widths[c]) }.join("  ")]
          cells.each do |row|
            lines << cols.map { |c| row[c].ljust(widths[c]) }.join("  ")
          end
          lines.join("\n")
        end

        # A table cell: the value, with a long text clipped so one long
        # title does not stretch the table off the screen.
        def table_cell(value)
          text = value.to_s
          text.length > 60 ? "#{text[0, 59]}…" : text
        end
      end

      no_commands do
        def relaton_config
          Relaton::Logger.configure do |conf|
            if options[:verbose]
              conf.logger_pool[:default].add_level :info
            else
              conf.logger_pool[:default].remove_level :info
            end
          end
        end

        # Resolve the source folder for `index`. Locally it's just DATA-DIR
        # (default ./data). With --flavor/--repo it shallow-clones the GitHub
        # repo into a temp dir and yields its data/ subfolder plus sensible
        # defaults for the raw-YAML base URL and page title. The temp clone is
        # removed after the block returns.
        def with_index_source(data_dir)
          subdir = data_dir || "data"
          if options[:flavor] || options[:repo]
            repo = options[:repo] || "relaton/relaton-data-#{options[:flavor]}"
            flavor = options[:flavor] ||
              repo.split("/").last.sub(/\Arelaton-data-/, "")
            Dir.mktmpdir("relaton-index-") do |tmp|
              branch = clone_data_repo(repo, options[:branch], tmp)
              base = "https://raw.githubusercontent.com/#{repo}/#{branch}"
              yield File.join(tmp, subdir), base, "#{flavor.upcase} Index"
            end
          else
            yield subdir, nil, nil
          end
        end

        # Shallow-clone ORG/NAME into `dest`; return the checked-out branch name.
        def clone_data_repo(repo, branch, dest)
          url = "https://github.com/#{repo}.git"
          cmd = ["git", "clone", "--depth", "1", "--single-branch"]
          cmd += ["--branch", branch] if branch
          cmd += [url, dest]
          Relaton::Cli::Util.info "Cloning #{url}…"
          unless system(*cmd, out: File::NULL, err: File::NULL)
            raise Thor::Error,
                  "Failed to clone #{url}. Check the repo/branch name and that git is installed."
          end
          branch || `git -C #{Shellwords.escape(dest)} rev-parse --abbrev-ref HEAD`.strip
        end
      end
    end

    private

    DATE_FILTER_FORMAT = /\A\d{4}(-\d{2}(-\d{2})?)?\z/

    def parse_date_option(value, name)
      return unless value

      unless value.match?(DATE_FILTER_FORMAT)
        raise ArgumentError,
          "Invalid #{name}: #{value.inspect}. Expected YYYY, YYYY-MM, or YYYY-MM-DD."
      end
      parts = value.split("-").map(&:to_i)
      Date.new(*parts.concat([1] * (3 - parts.size)))
    rescue Date::Error
      raise ArgumentError,
        "Invalid #{name}: #{value.inspect}. Date components are out of range."
    end

    def validate_date_range(date_after, date_before)
      return unless date_after && date_before
      return if date_after < date_before

      raise ArgumentError,
        "Invalid date range: --publication-date-after (#{date_after}) must be before --publication-date-before (#{date_before})."
    end

    # `--api` / `--no-api` (relaton#535) sets the API tier for this command;
    # no flag keeps the configuration (RELATON_USE_API, else off). Offline
    # mode still makes no request. The command restores the value it
    # returns (#restore_api_option), so a caller that runs the CLI in its
    # own process keeps its configuration.
    #
    # @return [Boolean, nil] the configured value, to restore
    def apply_api_option(options)
      config = Relaton::Db.configuration
      was = config.use_api
      config.use_api = options[:api] unless options[:api].nil?
      was
    end

    # @param was [Boolean, nil] what #apply_api_option returned; nil when
    #   the command stopped before it
    def restore_api_option(was)
      Relaton::Db.configuration.use_api = was unless was.nil?
    end

    # @param code [String]
    # @param options [Hash]
    # @option options [String] :type
    # @option options [String, NilClass] :format
    # @option options [Integer, NilClass] :year
    # @return [String, nil]
    def fetch_document(code, options) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity,Metrics/AbcSize,Metrics/MethodLength
      year, dup_opts = fetch_opts options
      if (processor = Relaton::Db::Registry.instance.by_type options[:type]&.upcase)
        doc = Relaton.db.fetch_std code, year, processor.short, **dup_opts
      elsif options[:type] then return
      else doc = Relaton.db.fetch(code, year, **dup_opts)
      end
      return "No matching bibliographic entry found" unless doc

      serialize doc, options[:format]
    rescue Relaton::UnknownReferenceError => e
      # No flavor recognizes the reference: log it, return no document (the
      # command then prints the supported types).
      Util.warn e.message
      nil
    rescue Pubid::Errors::Error
      %("#{code}" is not a recognized standards identifier)
    rescue Relaton::RequestError, Relaton::NotInLocalStoreError => e
      # A transport failure, or offline mode with no stored entry
      # (relaton#536): print the reason instead of a backtrace.
      e.message
    end

    # `relaton fetch CODE...` with several codes (relaton#1009): one
    # `Db#fetch_many` call, so the API-eligible references travel in one
    # `POST /v3/documents/batch` per 100 instead of one request each. With
    # `--type` the flavor is named per code, which `fetch_many` does not
    # take: that option keeps the per-code path.
    def fetch_many_documents(codes)
      if options[:type]
        codes.each do |code|
          puts(fetch_document(code, options) || supported_type_message)
        end
        return
      end

      year, opts = fetch_opts options
      docs = Relaton.db.fetch_many(codes, year: year, opts: opts)
      docs.each do |doc|
        puts(doc ? serialize(doc, options[:format]) :
          "No matching bibliographic entry found")
      end
    rescue Relaton::UnknownReferenceError => e
      Util.warn e.message
      puts supported_type_message
    rescue Pubid::Errors::Error
      puts "One of the references is not a recognized standards identifier"
    rescue Relaton::RequestError, Relaton::NotInLocalStoreError => e
      puts e.message
    end

    # The fetch options for `Relaton::Db#fetch` / `fetch_many`: the CLI
    # option names converted to the Db option keys, the date options parsed
    # and their range checked.
    #
    # @param options [Hash]
    # @return [Array(String, nil, Hash)] the year and the Db options
    def fetch_opts(options)
      year = options[:year]&.to_s
      # `api` is the CLI's switch (#apply_api_option), not a fetch option.
      opts = options.dup.transform_keys { |k| k.to_s.gsub("-", "_").to_sym }
      opts.delete :api
      %i[publication_date_before publication_date_after].each do |key|
        if opts[key]
          opts[key] = parse_date_option(
            opts[key], key.to_s.tr("_", "-").prepend("--")
          )
        end
      end
      validate_date_range opts[:publication_date_after],
                          opts[:publication_date_before]
      [year, opts]
    end

    # @param doc [Relaton::Bib::ItemData]
    # @param format [String]
    # @return [String]
    def serialize(doc, format)
      case format
      when "yaml", "yml" then doc.to_yaml
      when "bibtex" then doc.to_bibtex
      when "json" then doc.to_json
      else doc.to_xml bibdata: true
      end
    end

    def supported_type_message
      ["Recognised types:", registered_types.sort.join(", ")].join(" ")
    end

    def registered_types
      @registered_types ||=
        Relaton::Db::Registry.instance.processors.each.map { |_n, pr| pr.prefix }
    end
  end
end
