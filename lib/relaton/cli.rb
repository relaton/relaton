require "fileutils"
require "moxml"
require_relative "context"
require_relative "bibdata_parser"
require "thor"
require "thor/hollaback"
require_relative "cli/util"
require_relative "cli/command"

module Relaton
  def self.db(dir = nil)
    Cli.relaton dir
  end

  module Cli
    class RelatonDb
      # Per-Ractor: a process-global Singleton raises Ractor::IsolationError
      # in a non-main Ractor; each Ractor keeps its own handle
      # (Relaton::Context).
      def self.instance
        Relaton::Context.current.fetch(:cli_relaton_db) { new }
      end

      DBCONF = "#{Dir.home}/.relaton/dbpath".freeze

      # @param dir [String, nil]
      # @return [Relaton::Db]
      def db(dir)
        if dir
          FileUtils.mkdir_p File.dirname(DBCONF)
          File.write DBCONF, dir, encoding: "UTF-8"
          @db = Relaton::Db.new dir, nil
        else
          @db ||= Relaton::Db.new dbpath, nil
        end
      end

      private

      # @return [String] path to DB
      def dbpath
        if File.exist?(DBCONF)
          File.read(DBCONF, encoding: "UTF-8")
        else "#{Dir.home}/.relaton/cache"
        end
      end
    end

    class << self
      def version
        # One gem, one version.
        puts "relaton => #{Relaton::VERSION}"
      end

      def start(arguments)
        Relaton::Cli::Command.start(arguments)
      end

      # Relaton
      #
      # Based on current setup, we need to initiate a Db instance to
      # register all of it's supported processor backends. To make it
      # easier we have added it as a class method so we can use this
      # whenever necessary.
      #
      # @param dir [String, nil]
      # @return [Relaton::Db]
      def relaton(dir)
        RelatonDb.instance.db dir
      end

      # Pick the flavor processor from the first docidentifier, in any
      # namespace, and hand it the XML with no namespaces (relaton#581).
      # Delegates to the library-level reader (relaton#593); kept as the
      # CLI's public entry.
      #
      # @param xml [String] a bibdata or bibitem
      # @return [Relaton::Bib::ItemData, nil] nil when the source is not XML
      def parse_xml(xml)
        Relaton::BibdataParser.parse(xml)
      end

      # The flavor processor a bibdata's first docidentifier names
      # (relaton#593); delegates to the library-level reader.
      #
      # @param doc [Moxml::Document]
      # @return [Relaton::Core::Processor, nil]
      def processor(doc)
        Relaton::BibdataParser.processor_for(doc)
      end
    end
  end
end
