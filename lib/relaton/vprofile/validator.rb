# frozen_string_literal: true

require "json"
require "uri"

require_relative "../shareable"

module Relaton
  module VProfile
    # The validator of a directory of profile documents. A directory is
    # valid when every document parses as JSON and carries the context of
    # a class the validator knows, the identifiers are absolute URIs or
    # IRIs and unique across the directory, the references the documents
    # state resolve to documents the directory holds, and the graph of
    # the parents of the organizations is free of cycles.
    #
    # The validator reads the documents of a directory and reports one
    # entry per finding, in the order of the paths. A directory that
    # produces no finding is valid.
    class Validator
      # The document classes the validator knows, by the context the
      # document states. A class the gem gains joins this table, and the
      # documents that state its context validate against it.
      DOCUMENT_CLASSES = {
        Organization::CONTEXT => Organization,
        Person::CONTEXT => Person,
        PersonalName::CONTEXT => PersonalName,
        Affiliation::CONTEXT => Affiliation,
        AffiliationRole::CONTEXT => AffiliationRole,
        Relationship::CONTEXT => Relationship,
        AffiliationDisplay::CONTEXT => AffiliationDisplay,
      }.freeze

      # The members of each document class that state the identifier of
      # another document, by the class. A reference a document states must
      # resolve to a document the directory holds. The parents of an
      # organization additionally form the graph the validator walks for
      # cycles.
      REFERENCE_MEMBERS = Relaton::Shareable.deep_freeze({
        Organization => %i[parent successor predecessor renamed_to],
        Person => %i[affiliations],
        PersonalName => [],
        Affiliation => %i[roles],
        AffiliationRole => %i[organizations],
        Relationship => [],
        AffiliationDisplay => %i[affiliation organizations],
      })

      # The member whose references form the graph the validator walks for
      # cycles: the parents of an organization.
      CYCLE_MEMBER = :parent

      attr_reader :root, :errors

      def initialize(root)
        @root = root
        @errors = []
      end

      class << self
        # Validates a directory and returns the validator, whose {#ok?}
        # states the outcome and whose {#report} states the findings.
        #
        # @param root [String] the root of the directory
        # @return [Validator]
        def validate(root)
          validator = new(root)
          validator.validate
          validator
        end
      end

      # Reads and checks every document of the directory.
      #
      # @return [Validator] self
      def validate
        documents = read_documents
        check_references(documents)
        check_manifest(documents)
        self
      end

      # Whether the directory produced no finding.
      #
      # @return [Boolean]
      def ok?
        @errors.empty?
      end

      # The findings of the validation, one line per entry, with the
      # summary last.
      #
      # @return [String]
      def report
        @errors.map do |error|
          "#{error[:path]}: #{error[:check]}: #{error[:message]}"
        end << summary
      end

      private

      # Reads every document of the directory: the JSON parsed, the
      # context checked, the document deserialized against the class its
      # context names, and the identifier and the references collected
      # under the identifier. Documents that fail to read produce a
      # finding and are left out of the collection.
      #
      # @return [Hash<String, Hash>] the document of each identifier
      def read_documents
        documents = {}
        paths = {}

        document_paths.each do |path|
          raw = read_file(path)
          next unless raw

          json = read_json(path, raw)
          next unless json

          record = read_document(path, json)
          next unless record

          uid = json["@id"]
          unless uid
            add(path, "identifier", "the document states no identifier")
            next
          end

          unless absolute_uri?(uid)
            add(path, "identifier", "#{uid} is not an absolute URI")
            next
          end

          if documents.key?(uid)
            add(path, "identifier",
                "#{uid} is already stated by #{paths[uid]}")
            next
          end

          paths[uid] = path
          documents[uid] = record
        end

        documents
      end

      # The paths of the documents of the directory, in the order of the
      # paths, relative to the root. The manifest is not a document.
      #
      # @return [Array<String>]
      def document_paths
        Dir.glob(File.join(@root, "**", "*.jsonld")).sort
           .map { |path| path.delete_prefix("#{@root}/") }
           .reject { |path| File.basename(path) == "MANIFEST.jsonld" }
      end

      # Parses the JSON of a document.
      #
      # @param path [String]
      # @param raw [String]
      # @return [Hash, nil] the JSON
      def read_json(path, raw)
        JSON.parse(raw)
      rescue JSON::ParserError => e
        add(path, "json", e.message.lines.first.to_s.strip)
        nil
      end

      # Deserializes one document against the class its context names, and
      # collects its identifier and its references. A context the validator
      # does not know, or a document that does not deserialize, produces a
      # finding.
      #
      # @param path [String]
      # @param json [Hash]
      # @return [Hash, nil] the identifier, the parents, and the references
      def read_document(path, json)
        context = json["@context"]
        klass = DOCUMENT_CLASSES[context]
        unless klass
          add(path, "context",
              "#{context.inspect} is not a context the validator knows")
          return nil
        end

        document = klass.from_json(JSON.generate(json))
        record = { path: path, references: {} }
        REFERENCE_MEMBERS.fetch(klass).each do |member|
          record[:references][member] = Array(document.public_send(member))
        end
        record
      rescue StandardError => e
        add(path, "model", e.message.lines.first.to_s.strip)
        nil
      end

      # Checks the references of the directory: every reference resolves
      # to a document the directory holds, and the graph of the parents is
      # free of cycles.
      #
      # @param documents [Hash<String, Hash>]
      # @return [void]
      def check_references(documents)
        documents.each_value do |record|
          record[:references].each do |member, uids|
            uids.each do |uid|
              next if documents.key?(uid)

              add(record[:path], member.to_s,
                  "#{uid} is not held by the directory")
            end
          end
        end

        check_cycles(documents)
      end

      # Finds the cycles of the graph of the parents. The organizations the
      # peeling of the leaves leaves behind are on a cycle or below one;
      # following the parents of each, through the organizations left, an
      # organization whose parents repeat states the cycle itself, and an
      # organization left that names none of the left is below a cycle the
      # walk of another states.
      #
      # @param documents [Hash<String, Hash>]
      # @return [void]
      def check_cycles(documents)
        edges = {}
        documents.each do |uid, record|
          parents = record[:references][CYCLE_MEMBER]
          next unless parents

          parents = parents.select { |uid| documents.key?(uid) }
          edges[uid] = parents unless parents.empty?
        end

        remaining = peel_leaves(edges)
        remaining.each do |uid|
          next if @errors.any? do |error|
            error[:check] == "cycle" && cycle_uids(error).include?(uid)
          end

          cycle = walk_cycle(edges, remaining, uid)
          next unless cycle

          add(documents[cycle.first][:path], "cycle",
              "the parents repeat: #{cycle.join(' -> ')} -> #{cycle.first}")
        end
      end

      # The organizations a cycle finding states.
      #
      # @param error [Hash]
      # @return [Array<String>]
      def cycle_uids(error)
        error[:message].split(": ").last.split(" -> ")
      end

      # Removes the organizations nothing names and the organizations only
      # removed organizations name, until every organization left names or
      # is named by a cycle.
      #
      # @param edges [Hash<String, Array<String>>]
      # @return [Array<String>]
      def peel_leaves(edges)
        indegree = Hash.new(0)
        edges.each_value { |parents| parents.each { |uid| indegree[uid] += 1 } }

        queue = edges.keys.select { |uid| indegree[uid].zero? }
        until queue.empty?
          uid = queue.pop
          (edges[uid] || []).each do |parent|
            indegree[parent] -= 1
            queue << parent if indegree[parent].zero?
          end
        end

        indegree.select { |_, count| count.positive? }.keys.sort
      end

      # Follows the parents of an organization, through the organizations
      # the peeling left, until an organization repeats, and returns the
      # cycle it passed.
      #
      # @param edges [Hash<String, Array<String>>]
      # @param left [Array<String>] the organizations the peeling left
      # @param uid [String]
      # @return [Array<String>, nil]
      def walk_cycle(edges, left, uid)
        seen = {}
        order = []
        node = uid
        until seen.key?(node)
          parents = Array(edges[node]).select { |parent| left.include?(parent) }
          return nil if parents.empty?

          seen[node] = order.size
          order << node
          node = parents.first
        end

        order[seen[node]..]
      end

      # Checks the manifest of the directory where it states one: the
      # document count it states is the count the directory holds, and it
      # states the generator that wrote the documents.
      #
      # @param documents [Hash<String, Hash>]
      # @return [void]
      def check_manifest(documents)
        path = "MANIFEST.jsonld"
        return unless File.exist?(File.join(@root, path))

        raw = read_file(path)
        return unless raw

        json = begin
          JSON.parse(raw)
        rescue JSON::ParserError => e
          add(path, "json", e.message.lines.first.to_s.strip)
          return
        end

        count = json["documents"]
        if count != documents.size
          add(path, "manifest",
              "states #{count} documents, the directory holds #{documents.size}")
        end

        return if json["generated_by"].is_a?(Hash)

        add(path, "manifest", "states no generator")
      end

      # Reads a file of the directory and records a finding where it
      # cannot be read.
      #
      # @param path [String]
      # @return [String, nil]
      def read_file(path)
        File.read(File.join(@root, path), encoding: "UTF-8")
      rescue StandardError => e
        add(path, "read", e.message.lines.first.to_s.strip)
        nil
      end

      # Whether the value is an absolute URI or IRI: a scheme followed by
      # the rest of the identifier. The identifiers of the directory are
      # URIs of RFC 3986 or IRIs of RFC 3987, and a path may carry the
      # characters an IRI carries.
      #
      # @param value [String]
      # @return [Boolean]
      def absolute_uri?(value)
        value.match?(/\A[a-z][a-z0-9+.-]*:\//i)
      rescue StandardError
        false
      end

      # Records one finding.
      #
      # @param path [String]
      # @param check [String]
      # @param message [String]
      # @return [void]
      def add(path, check, message)
        @errors << { path: path, check: check, message: message }
      end

      # The summary of the validation.
      #
      # @return [String]
      def summary
        state = @errors.empty? ? "Valid" : "Invalid"
        noun = @errors.size == 1 ? "error" : "errors"
        "#{state}: #{@errors.size} #{noun}"
      end
    end
  end
end
