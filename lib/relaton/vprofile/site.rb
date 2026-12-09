# frozen_string_literal: true

require "cgi"
require "fileutils"
require "json"
require "pathname"

module Relaton
  module VProfile
    # The site of a directory of profile documents: one page per body of
    # the directory that shows the structure the directory holds, and an
    # index that shows what every body holds. The site is written as
    # static HTML, in the order of the paths and the names, so a run over
    # the same directory writes the same site.
    #
    # The page of a body renders the units it holds as the tree their
    # parents state, each unit with its kind, its status at present and
    # the identifier a consumer dereferences, and the persons the register
    # holds for the body, each with the role it holds, the unit it holds
    # it in and the term of the role.
    class Site
      attr_reader :root, :out

      def initialize(root, out)
        @root = root
        @out = out
        @documents = {}
        @errors = []
      end

      class << self
        # Renders the site of a directory into the output directory.
        #
        # @param root [String] the root of the documents
        # @param out [String] the directory to write the site into
        # @return [String] the path of the index page
        def render(root, out)
          site = new(root, out)
          site.render
          site.index_path
        end
      end

      # Reads every document of the directory and writes the site.
      #
      # @return [String] the path of the index page
      def render
        read_documents
        FileUtils.mkdir_p(@out)
        bodies.each { |body| write_body(body) }
        write_index
        index_path
      end

      # The path of the index page.
      #
      # @return [String]
      def index_path
        File.join(@out, "index.html")
      end

      private

      # The bodies of the directory, in the order of their names. A body
      # is an organization whose identifier places it at the root of the
      # directory, `…/orgs/<body>`.
      #
      # @return [Array<Hash>]
      def bodies
        @bodies ||= begin
          list = @documents.values
                           .select { |d| d[:klass] == Organization && body_of?(d[:uid]) }
                           .map { |d| { uid: d[:uid], key: body_key(d[:uid]), doc: d[:model] } }
                           .sort_by { |b| [name_of(b[:doc]).to_s.downcase, b[:key]] }
          list.each_with_object({}) { |b, h| h[b[:key]] = b }.values
        end
      end

      # The key a body's identifier states: the one path segment after
      # the orgs namespace, `…/orgs/<body>`. An organization the
      # directory holds deeper, as `…/orgs/ogc/tc`, is no body.
      #
      # @param uid [String]
      # @return [String, nil]
      def body_key(uid)
        path = uid.sub(%r{\A[a-z][a-z0-9+.-]*://[^/]+}, "")
        path =~ %r{\A/orgs/([^/]+)\z} ? Regexp.last_match(1) : nil
      end

      # Whether an identifier places an organization at the root of the
      # directory.
      #
      # @param uid [String]
      # @return [Boolean]
      def body_of?(uid)
        !body_key(uid).nil?
      end

      # Reads every document of the directory: the JSON parsed, the
      # context dispatched to its class, the model deserialized. A
      # document that does not read is left out of the site.
      #
      # @return [void]
      def read_documents
        Dir.glob(File.join(@root, "**", "*.jsonld")).sort.each do |path|
          next if File.basename(path) == "MANIFEST.jsonld"

          json = JSON.parse(File.read(path, encoding: "UTF-8"))
          klass = Validator::DOCUMENT_CLASSES[json["@context"]]
          next unless klass

          document = klass.from_json(JSON.generate(json))
          @documents[document.uid] = { path: path, uid: document.uid,
                                       klass: klass, model: document }
        rescue StandardError => e
          @errors << "#{Pathname.new(path).relative_path_from(@root)}: " \
                     "#{e.message.lines.first.to_s.strip}"
        end
      end

      # The name of an organization: the name of the first entry of its
      # presentation.
      #
      # @param doc [Organization]
      # @return [LocalizedText, nil]
      def name_of(doc)
        information = doc.information || []
        information.first&.name
      end

      # The name of the unit an identifier states, where the directory
      # holds it.
      #
      # @param uid [String]
      # @return [String, nil]
      def unit_name(uid)
        doc = @documents[uid]
        return nil unless doc && doc[:klass] == Organization

        name_of(doc[:model]).to_s
      end

      # The status of an organization at present: the first status its
      # document states.
      #
      # @param doc [Organization]
      # @return [Status, nil]
      def status_of(doc)
        (doc.status || []).first
      end

      # The units of a body, as the tree their parents state. The units
      # of a body are the organizations its identifiers place under it,
      # `…/units/<body>/…` and the deeper organizations it holds, as
      # `…/orgs/ogc/tc`; the children of a unit are the units that name
      # it, and the roots are the units that name the body itself or no
      # held parent.
      #
      # @param body [Hash]
      # @return [Hash]
      def tree_of(body)
        body_uid = body[:uid]
        key = body[:key]
        held = %r{/orgs/#{Regexp.escape(key)}(/|\z)|/units/#{Regexp.escape(key)}(/|\z)}
        units = @documents.values.select do |d|
          d[:klass] == Organization && d[:uid] =~ held && d[:uid] != body_uid
        end

        children = Hash.new { |h, k| h[k] = [] }
        roots = []
        units.sort_by { |d| [name_of(d[:model]).to_s.downcase, d[:uid]] }
             .each do |d|
          parents = Array(d[:model].parent).select do |uid|
            @documents.key?(uid) && @documents[uid][:klass] == Organization
          end
          anchor = parents.find { |uid| uid =~ held }
          if anchor && anchor != body_uid
            children[anchor] << d[:uid]
          else
            roots << d[:uid]
          end
        end

        { units: units, roots: roots, children: children }
      end

      # The depth the tree of a body reaches.
      #
      # @param tree [Hash]
      # @return [Integer]
      def depth_of(tree, uid = nil, depth = 0)
        roots = uid ? tree[:children][uid] : tree[:roots]
        return depth if roots.empty?

        roots.map { |child| depth_of(tree, child, depth + 1) }.max
      end

      # The persons of a body: the roles the directory holds for it, each
      # with the person that holds the role, the unit the role is held
      # in, and the term the role applies for. The body a role belongs to
      # is the one its identifier places it under, `…/persons/<body>/…`.
      #
      # @param key [String]
      # @return [Array<Hash>]
      def persons_of(key)
        roles = @documents.values
                          .select { |d| d[:klass] == AffiliationRole }
                          .select { |d| d[:uid] =~ %r{/persons/#{Regexp.escape(key)}/} }
        roles.map do |d|
          role = d[:model]
          unit = Array(role.organizations).map { |uid| unit_name(uid) }.compact
          person = person_name_of(d[:uid])
          { title: role.title.to_s, units: unit,
            person: person, validity: role.validity }
        end.sort_by { |p| [p[:person].to_s.downcase, p[:title].downcase] }
      end

      # The name of the person that holds a role: the affiliation whose
      # roles state the role, and the person the affiliation belongs to.
      #
      # @param role_uid [String]
      # @return [String, nil]
      def person_name_of(role_uid)
        affiliation = @documents.values.find do |d|
          d[:klass] == Affiliation && Array(d[:model].roles).include?(role_uid)
        end
        return nil unless affiliation

        person_uid = affiliation[:uid].sub(%r{/affiliation/[^/]+\z}, "")
        name_doc = @documents["#{person_uid}/name"]
        return "" unless name_doc

        name_doc[:model].complete_name.to_s
      end

      # The kinds of a unit, as the body states it and as the kinds
      # scheme shares it.
      #
      # @param doc [Organization]
      # @return [String, nil]
      def kind_of(doc)
        return nil unless doc.kind

        parts = [doc.kind.concept, doc.kind.shared].compact
        parts.join(" / ") unless parts.empty?
      end

      # Writes the page of one body.
      #
      # @param body [Hash]
      # @return [void]
      def write_body(body)
        tree = tree_of(body)
        persons = persons_of(body[:key])
        dir = File.join(@out, body[:key])
        FileUtils.mkdir_p(dir)
        File.write(File.join(dir, "index.html"), body_page(body, tree, persons),
                   encoding: "UTF-8")
      end

      # Writes the index page.
      #
      # @return [void]
      def write_index
        File.write(index_path, index_page, encoding: "UTF-8")
      end

      # The page of one body.
      #
      # @param body [Hash]
      # @param tree [Hash]
      # @param persons [Array<Hash>]
      # @return [String]
      def body_page(body, tree, persons)
        page(title: name_of(body[:doc]).to_s) do
          <<~HTML
            #{header(body[:doc])}
            #{units_section(body, tree)}
            #{persons_section(persons)}
          HTML
        end
      end

      # The header of a body page: the name, the identifier and the fact
      # counts.
      #
      # @param doc [Organization]
      # @return [String]
      def header(doc)
        <<~HTML
          <p class="uid"><a href="#{h doc.uid}">#{h doc.uid}</a></p>
        HTML
      end

      # The units section of a body page: the tree of the units.
      #
      # @param body [Hash]
      # @param tree [Hash]
      # @return [String]
      def units_section(body, tree)
        return "<section><h2>Units</h2><p>The register holds the body " \
               "itself; its structure is not parsed yet.</p></section>" \
          if tree[:units].empty?

        <<~HTML
          <section>
            <h2>Units</h2>
            <p>#{tree[:units].size} #{tree[:units].size == 1 ? "unit" : "units"}, #{depth_of(tree)} #{depth_of(tree) == 1 ? "level" : "levels"} deep.</p>
            <ul class="tree">
              #{tree[:roots].map { |uid| unit_node(uid, tree) }.join}
            </ul>
          </section>
        HTML
      end

      # The node of one unit of the tree, and its children.
      #
      # @param uid [String]
      # @param tree [Hash]
      # @return [String]
      def unit_node(uid, tree)
        doc = @documents[uid][:model]
        status = status_of(doc)
        status_text = status ? "#{status.value}" +
          (status.certainty == "inferred" ? " (inferred)" : "") : nil
        children = tree[:children][uid]
        <<~HTML
          <li>
            <a href="#{h uid}">#{h name_of(doc).to_s}</a>
            #{'<span class="kind">' + h(kind_of(doc).to_s) + "</span>" if kind_of(doc)}
            #{'<span class="status">' + h(status_text) + "</span>" if status_text}
            #{children.empty? ? "" : "<ul>#{children.map { |c| unit_node(c, tree) }.join}</ul>"}
          </li>
        HTML
      end

      # The persons section of a body page.
      #
      # @param persons [Array<Hash>]
      # @return [String]
      def persons_section(persons)
        return "<section><h2>Persons</h2><p>The register holds no " \
               "persons for this body.</p></section>" if persons.empty?

        rows = persons.map do |p|
          term = p[:validity]
          term_text = term ? "#{term.valid_from}#{" – #{term.valid_to}" if term.valid_to}" : nil
          "<tr><td>#{h p[:person].to_s}</td><td>#{h p[:title]}</td>" \
            "<td>#{h p[:units].join(", ")}</td>" \
            "<td>#{h term_text.to_s}</td></tr>"
        end
        <<~HTML
          <section>
            <h2>Persons</h2>
            <p>#{persons.size} roles held.</p>
            <table>
              <tr><th>Person</th><th>Role</th><th>Unit</th><th>Term</th></tr>
              #{rows.join}
            </table>
          </section>
        HTML
      end

      # The index page: one row per body of the directory.
      #
      # @return [String]
      def index_page
        rows = bodies.map do |body|
          tree = tree_of(body)
          persons = persons_of(body[:key]).size
          units = tree[:units].size
          depth = units.zero? ? "—" : "#{depth_of(tree)} #{depth_of(tree) == 1 ? "level" : "levels"}"
          "<tr><td><a href=\"#{body[:key]}/\">#{h name_of(body[:doc]).to_s}</a></td>" \
            "<td>#{h body[:key]}</td><td>#{units}</td><td>#{depth}</td>" \
            "<td>#{persons}</td></tr>"
        end
        page(title: "The structures of the standards bodies") do
          <<~HTML
            <p>The register holds #{bodies.size} bodies. Each page shows
            the structure the register holds of one body: its units as
            their parents state them, and the persons the body's records
            hold.</p>
            <table>
              <tr><th>Body</th><th>Key</th><th>Units</th><th>Depth</th><th>Roles</th></tr>
              #{rows.join}
            </table>
            #{"<p>#{h @errors.join('; ')}</p>" unless @errors.empty?}
          HTML
        end
      end

      # The skeleton of a page.
      #
      # @param title [String]
      # @return [String] the page with the body yielded inside
      def page(title:)
        <<~HTML
          <!DOCTYPE html>
          <html lang="en">
          <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>#{h title} — the vProfile register of relaton</title>
          <style>
          body { font-family: system-ui, sans-serif; margin: 2rem auto; max-width: 60rem; padding: 0 1rem; color: #1a1a2e; }
          table { border-collapse: collapse; width: 100%; margin: 1rem 0; }
          th, td { border: 1px solid #d4d4d8; padding: .4rem .6rem; text-align: left; font-size: .95rem; }
          th { background: #f4f4f5; }
          ul.tree, ul.tree ul { list-style: none; padding-left: 1.2rem; }
          ul.tree > li { margin: .3rem 0; }
          .kind, .status { color: #6b7280; font-size: .85rem; padding: 0 .4rem; }
          .uid a { color: #4f46e5; font-family: ui-monospace, monospace; font-size: .85rem; word-break: break-all; }
          a { color: #4f46e5; text-decoration: none; }
          a:hover { text-decoration: underline; }
          </style>
          </head>
          <body>
          <h1>#{h title}</h1>
          #{yield}
          <p><a href="/">Index</a></p>
          </body>
          </html>
        HTML
      end

      # Escapes a value for the HTML the site writes.
      #
      # @param value [Object]
      # @return [String]
      def h(value)
        CGI.escapeHTML(value.to_s)
      end
    end
  end
end
