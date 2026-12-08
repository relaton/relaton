# frozen_string_literal: true

module Relaton
  module VProfile
    module Converters
      # What a conversion into the profile wrote, and what it left out. A
      # conversion reads a source the profile states no member for parts of,
      # so it reports every fact it did not carry: the facts it set aside
      # because no member of the profile states them, and the facts it
      # deferred because a member of the profile states them but the wave
      # that carries them has not run -- the members, posts and liaisons of
      # the register, which the persons wave carries.
      #
      #   report = Converters::FromRegister.convert("register", "out")
      #   puts report
      class Report
        # @return [Array<String>] the paths written
        attr_reader :written

        # @return [Hash{String => Integer}] what no member states, by kind
        attr_reader :set_aside

        # @return [Hash{String => Integer}] what a later wave carries, by
        # kind
        attr_reader :deferred

        # @return [String] what the documents the report counts are
        # called, as the first line of the report names them
        attr_reader :subject

        # @param subject [String] what the documents the report counts are
        #   called
        def initialize(subject = "organization documents")
          @written = []
          @set_aside = {}
          @deferred = {}
          @subject = subject
        end

        # Records a document written
        #
        # @param path [String]
        # @return [Array<String>]
        def written!(path)
          written << path
        end

        # Counts facts no member of the profile states, by kind; nothing is
        # counted where there is none
        #
        # @param what [String] the kind of fact
        # @param count [Integer] how many
        # @return [Integer]
        def set_aside!(what, count = 1)
          return count unless count.positive?

          set_aside[what] = set_aside.fetch(what, 0) + count
        end

        # Counts facts a later wave carries, by kind
        #
        # @param what [String] the kind of fact
        # @param count [Integer] how many
        # @return [Integer]
        def defer!(what, count = 1)
          return count unless count.positive?

          deferred[what] = deferred.fetch(what, 0) + count
        end

        # The report as a task prints it: what was written and where, then
        # what was set aside and what was deferred, each by kind
        #
        # @return [String]
        def to_s
          [
            "Wrote #{written.length} #{subject}",
            counted("Set aside", set_aside),
            counted("Deferred", deferred),
          ].join("\n")
        end

        private

        # One line of the report: the kinds of a section with their counts,
        # or the statement that the section holds nothing
        #
        # @param label [String]
        # @param counts [Hash{String => Integer}]
        # @return [String]
        def counted(label, counts)
          return "#{label} nothing" if counts.empty?

          entries = counts.map { |what, count| "#{what} #{count}" }
          "#{label}: #{entries.join(', ')}"
        end
      end
    end
  end
end
