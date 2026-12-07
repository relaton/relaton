# frozen_string_literal: true

require "json"
require "time"

module Relaton
  module CommonProfile
    # The snapshot of a directory of profile documents: one MANIFEST.jsonld at
    # the root of the directory, stating what the directory holds -- the
    # documents per directory, the organizations and the units among them, the
    # feeds the documents cite with the latest time any of them was read, and
    # the generator that wrote it with its version.
    #
    #   Relaton::CommonProfile::Manifest.write("organizations")
    module Manifest
      # The name of the file a directory's manifest is written to
      FILE = "MANIFEST.jsonld"

      # The context of the manifest, a document of the directory itself
      CONTEXT = "https://relaton.org/jsonld/manifest"

      # The prefix of the identifier of an organization that is a body or a
      # body's organ rather than a unit of it
      ORGANIZATION_PREFIX = "https://relaton.org/orgs/"

      class << self
        #
        # The manifest of a directory of profile documents
        #
        # @param dir [String] the root of the directory
        # @return [Hash]
        def build(dir)
          pairs = documents_in(dir)
          {
            "@context" => CONTEXT,
            "@id" => "https://relaton.org/manifest",
            "generated_by" => generated_by,
            "documents" => pairs.length,
            "directories" => directories_of(dir, pairs),
          }
        end

        #
        # Writes the manifest of a directory of profile documents
        #
        # @param dir [String] the root of the directory
        # @return [String] the path written
        def write(dir)
          path = File.join(dir, FILE)
          File.write(path, "#{JSON.pretty_generate(build(dir))}\n",
                     encoding: "UTF-8")
          path
        end

        private

        def generated_by
          { "relaton" => Relaton::VERSION,
            "at" => Time.now.utc.iso8601 }
        end

        # The documents of a directory with the path each was read from, in
        # path order
        #
        # @param dir [String]
        # @return [Array(Array(String, Hash))]
        def documents_in(dir)
          Dir[File.join(dir, "**", "*.jsonld")]
            .reject { |path| File.basename(path) == FILE }
            .sort.map do |path|
              [path, JSON.parse(File.read(path, encoding: "UTF-8"))]
            end
        end

        # One entry per directory of documents, in name order: the documents
        # it holds, the organizations and the units among them, the feeds its
        # documents cite, and the latest time any of them was read
        #
        # @param dir [String]
        # @param pairs [Array(Array(String, Hash))] the documents with their
        #   paths
        # @return [Array<Hash>]
        def directories_of(dir, pairs)
          pairs.group_by { |path, _| directory_name(dir, path) }
            .sort.map { |name, held| entry(name, held.map(&:last)) }
        end

        # The name of the directory a document is written in, as its path
        # below the root of the directory
        #
        # @param dir [String]
        # @param path [String]
        # @return [String]
        def directory_name(dir, path)
          File.dirname(path).delete_prefix(dir).delete_prefix("/")
        end

        # The entry of one directory of documents
        #
        # @param name [String]
        # @param held [Array<Hash>] the documents of the directory
        # @return [Hash]
        def entry(name, held)
          sources = held.flat_map { |doc| doc["relaton:sources"] || [] }
          {
            "dir" => name,
            "documents" => held.length,
            "organizations" => held.count do |doc|
              doc["@id"].start_with?(ORGANIZATION_PREFIX)
            end,
            "feeds" => sources.filter_map { |source| source["feed"] }.uniq.sort,
            "fetched_at" => sources.filter_map { |source| source["at"] }.max,
          }
        end
      end
    end
  end
end
