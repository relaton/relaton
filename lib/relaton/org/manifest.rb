# frozen_string_literal: true

require "json"
require "yaml"

module Relaton
  module Org
    # The register surface a consumer can pin (the critique's D8, D9): one
    # MANIFEST.yaml at the root of a register, one entry per register directory
    # with what a consumer needs to cite a snapshot — the record count, the
    # feed, the fetch time, the relaton commit, the model version, the
    # vocabulary versions, and the rows the parser set aside where it reports
    # them — and the coverage of the register against the research: the bodies
    # it holds and the bodies the research examined that it does not.
    #
    #   Relaton::Org::Manifest.write("register", research: "org-units-research")
    module Manifest
      # The file a parser's rake task writes beside the records it reads, with
      # the rows the vocabularies held no role and no kind for
      SET_ASIDE = ".set_aside.json"

      # The file of a research checkout that declares its bodies
      BODIES = "bodies.yaml"

      # One register directory as the manifest states it
      Entry = Struct.new(:dir, :records, :feed, :fetched_at, :relaton_commit,
                         :model_version, :vocabularies, :set_aside,
                         keyword_init: true)

      class << self
        #
        # The manifest of a register directory
        #
        # @param dir [String] the root of the register
        # @param research [String, nil] the research repository, whose
        #   bodies.yaml names the bodies the register is covered against
        # @param commit [String, nil] the relaton commit that wrote the
        #   records, read from the repository where none is given
        # @return [Hash]
        def build(dir, research: nil, commit: nil)
          {
            "generated_by" => generated_by(commit || git_commit),
            "model_version" => Unit::SCHEMA_VERSION,
            "vocabularies" => vocabularies,
            "registers" => registers(dir, commit || git_commit),
            "coverage" => coverage(dir, research),
          }
        end

        #
        # Writes the manifest of a register directory
        #
        # @param dir [String] the root of the register
        # @param research [String, nil]
        # @param commit [String, nil]
        # @return [String] the path written
        def write(dir, research: nil, commit: nil)
          path = File.join(dir, "MANIFEST.yaml")
          File.write(path, YAML.dump(build(dir, research: research,
                                                commit: commit)),
                     encoding: "UTF-8")
          path
        end

        #
        # The register directories a register root holds, in name order
        #
        # @param dir [String]
        # @return [Array<String>]
        def register_dirs(dir)
          Dir.children(dir).select { |name| register_dir?(dir, name) }.sort
        end

        private

        def register_dir?(dir, name)
          File.directory?(File.join(dir, name)) &&
            !name.start_with?(".") && name != "readings"
        end

        def generated_by(commit)
          { "relaton" => Relaton::VERSION, "commit" => commit,
            "at" => Time.now.utc.iso8601 }
        end

        def registers(dir, commit)
          register_dirs(dir).map { |name| entry(dir, name, commit) }
        end

        def entry(dir, name, commit)
          records = records_in(File.join(dir, name))
          sources = sources_of(records)
          facts = entry_facts(dir, name, records, sources, commit)
          Entry.new(**facts).to_h.transform_keys(&:to_s)
        end

        def entry_facts(dir, name, records, sources, commit)
          facts = {
            dir: name, records: records.length, feed: feed_of(sources),
            fetched_at: sources.filter_map(&:at).max, relaton_commit: commit,
            model_version: Unit::SCHEMA_VERSION, vocabularies: vocabularies
          }
          set_aside = set_aside_of(dir, name)
          set_aside ? facts.merge(set_aside: set_aside) : facts
        end

        def sources_of(records)
          records.flat_map do |record|
            record.sources + record.status.filter_map(&:source)
          end
        end

        def feed_of(sources)
          feeds = sources.filter_map(&:feed).uniq.sort
          feeds.one? ? feeds.first : feeds
        end

        def records_in(dir)
          Dir[File.join(dir, "**", "*.yaml")].map do |path|
            Unit.from_yaml(File.read(path, encoding: "UTF-8"))
          end
        end

        # The rows the parser set aside, where its rake task wrote them
        def set_aside_of(dir, name)
          path = File.join(dir, name, SET_ASIDE)
          return nil unless File.exist?(path)

          JSON.parse(File.read(path, encoding: "UTF-8"))
        end

        def vocabularies
          Schemes.schemes.sort.to_h do |scheme|
            [scheme.to_s, Schemes.version(scheme)]
          end
        end

        # The coverage of the register: the bodies it holds, and against the
        # bodies the research checkout declares the bodies it does not. The
        # research repository states its bodies itself, in bodies.yaml at its
        # root; no file is counted by its name here. A research body names a
        # body whose register may be split (ITU's two sectors) or named
        # otherwise (JISC), so a body is held where a register directory
        # begins with its name.
        def coverage(dir, research)
          bodies = register_dirs(dir)
          stated = { "bodies" => bodies }
          return stated unless research

          researched = research_bodies(research)
          stated.merge(
            "research_bodies" => researched,
            "missing" => researched.reject do |body|
              bodies.any? { |name| name.start_with?(body) }
            end,
          )
        end

        # The bodies the research checkout declares, one file per body beside
        # the declaration
        def research_bodies(dir)
          declared_of(dir).sort
        end

        # The declaration the research checkout holds, with the bodies it
        # names checked against the files it holds
        def declared_of(dir)
          path = File.join(dir, BODIES)
          unless File.exist?(path)
            raise Error, "the research checkout #{dir} states its bodies " \
                         "in #{BODIES} and holds none"
          end

          declared = YAML.safe_load(File.read(path, encoding: "UTF-8"),
                                    permitted_classes: [], aliases: false)
            .fetch("bodies")
          files_of(dir, declared)
        end

        # The declared bodies that hold the file each names, refusing the
        # declaration that names a body the checkout holds no file for
        def files_of(dir, declared)
          absent = declared.reject do |name|
            File.exist?(File.join(dir, "#{name}.md"))
          end
          if absent.any?
            raise Error, "the research checkout #{dir} declares " \
                         "#{absent.join(', ')} and holds no file for it"
          end
          declared
        end

        def git_commit
          root = File.expand_path("../../..", __dir__)
          `git -C #{root} rev-parse HEAD 2>/dev/null`.strip
        end
      end
    end
  end
end
