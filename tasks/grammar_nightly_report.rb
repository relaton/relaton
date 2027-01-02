# frozen_string_literal: true

require "json"
require "open3"

# Report a grammar-nightly failure in one GitHub issue (relaton/relaton#1029).
#
# The nightly workflow (`.github/workflows/grammar-nightly.yml`) feeds the
# error output of a failed step to this script. One open issue is kept per
# title: the first failure opens it, later failures add a comment to it.
#
# Usage: ruby tasks/grammar_nightly_report.rb TITLE LOGFILE [--intro TEXT]
module GrammarNightlyReport
  class Error < StandardError; end

  # The last lines of the log carried in the issue body.
  LOG_TAIL_LINES = 200
  ISSUE_LIST_LIMIT = 100

  class << self
    # Report the failure, opening an issue or commenting on the open one that
    # already carries +title+.
    #
    # @param title [String] the issue title that identifies the failure class
    # @param log [String] the failed step's output
    # @param repository [String] "owner/repo"
    # @param run_url [String] the workflow run URL
    # @param intro [String, nil] the lead sentence of the issue body
    # @param gh [Proc, nil] runs `gh ARGS...` (with optional stdin) and returns
    #   [stdout, stderr, success]; defaults to the real `gh` CLI
    # @return [Symbol] :created when an issue was opened, :commented otherwise
    def report(title:, log:, repository:, run_url:, intro: nil, gh: nil)
      gh ||= method(:run_gh)
      number = find_open_issue(title, repository, gh)
      body = issue_body(log: log, run_url: run_url, intro: intro)
      if number
        call_gh(gh, ["issue", "comment", number.to_s, "--repo", repository,
                     "--body-file", "-"], body)
        :commented
      else
        call_gh(gh, ["issue", "create", "--repo", repository,
                     "--title", title, "--body-file", "-"], body)
        :created
      end
    end

    # @return [Integer, nil] the number of the open issue carrying +title+
    def find_open_issue(title, repository, gh)
      out = call_gh(gh, ["issue", "list", "--repo", repository, "--state",
                         "open", "--limit", ISSUE_LIST_LIMIT.to_s, "--json",
                         "number,title"])
      items = begin
        JSON.parse(out)
      rescue JSON::ParserError => e
        raise Error, "`gh issue list` did not return JSON: #{e.message}"
      end
      found = items.find { |item| item["title"] == title }
      found && found["number"]
    end

    # @return [String] the issue or comment body
    def issue_body(log:, run_url:, intro: nil)
      tail = log.to_s.lines.last(LOG_TAIL_LINES).join.chomp
      [
        intro || "The nightly grammar run failed.",
        "",
        "Run: #{run_url}",
        "",
        "```",
        tail,
        "```",
        "",
      ].join("\n")
    end

    # Run one `gh` command.
    #
    # @return [Array(String, String, Boolean)] stdout, stderr, success
    def run_gh(args, stdin = nil)
      options = {}
      options[:stdin_data] = stdin if stdin
      out, err, status = Open3.capture3("gh", *args, **options)
      [out, err, status.success?]
    rescue Errno::ENOENT
      ["", "gh is not installed", false]
    end

    private

    def call_gh(gh, args, stdin = nil)
      out, err, ok = gh.call(args, stdin)
      raise Error, "`gh #{args.join(' ')}` failed: #{err}" unless ok

      out
    end
  end
end

if $PROGRAM_NAME == __FILE__
  title, logfile, *rest = ARGV
  intro = rest.first == "--intro" ? rest[1] : nil
  unless title && logfile
    abort "usage: #{$PROGRAM_NAME} TITLE LOGFILE [--intro TEXT]"
  end

  repository = ENV.fetch("GITHUB_REPOSITORY")
  run_url = [
    ENV.fetch("GITHUB_SERVER_URL", "https://github.com"),
    repository, "actions", "runs", ENV.fetch("GITHUB_RUN_ID"),
  ].join("/")
  begin
    result = GrammarNightlyReport.report(
      title: title, log: File.read(logfile), repository: repository,
      run_url: run_url, intro: intro
    )
    puts "#{result} issue #{title.inspect}"
  rescue GrammarNightlyReport::Error => e
    warn e.message
    exit 1
  end
end
