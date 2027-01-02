# frozen_string_literal: true

# Self-contained unit specs for the grammar-nightly failure report helper
# (relaton/relaton#1029). No spec_helper / VCR needed — the module runs `gh`
# through an injected proc, and the CLI examples run a fake `gh` on PATH.
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "../../tasks/grammar_nightly_report"

RSpec.describe GrammarNightlyReport do
  let(:title) { "grammar: relaton-models main does not compile" }
  let(:repository) { "relaton/relaton" }
  let(:run_url) { "https://github.com/relaton/relaton/actions/runs/999" }

  # A recording fake of `gh`: +issues+ is the JSON array `issue list` prints;
  # +ok+ false makes every call fail with +err+ on stderr.
  def fake_gh(issues: [], ok: true, err: "boom")
    calls = []
    gh = lambda do |args, stdin = nil|
      calls << [args, stdin]
      return ["", err, false] unless ok

      if args.first(2) == %w[issue list]
        [JSON.generate(issues), "", true]
      else
        ["", "", true]
      end
    end
    [gh, calls]
  end

  describe ".report" do
    it "opens an issue when no open issue carries the title" do
      gh, calls = fake_gh(issues: [])
      result = described_class.report(title: title, log: "rake aborted!\nwrong",
                                      repository: repository, run_url: run_url,
                                      gh: gh)
      expect(result).to eq :created
      expect(calls.size).to eq 2
      list_args, = calls[0]
      expect(list_args.first(3)).to eq %w[issue list --repo]
      expect(list_args).to include("--state", "open", "--json", "number,title")
      args, body = calls[1]
      expect(args.first(2)).to eq %w[issue create]
      expect(args).to include("--title", title, "--repo", repository,
                              "--body-file", "-")
      expect(body).to include("Run: #{run_url}")
      expect(body).to include("rake aborted!\nwrong")
    end

    it "comments on the open issue that already carries the title" do
      gh, calls = fake_gh(issues: [
                            { "number" => 7, "title" => "other" },
                            { "number" => 42, "title" => title },
                          ])
      result = described_class.report(title: title, log: "log",
                                      repository: repository, run_url: run_url,
                                      gh: gh)
      expect(result).to eq :commented
      args, body = calls[1]
      expect(args.first(3)).to eq ["issue", "comment", "42"]
      expect(args).to include("--repo", repository, "--body-file", "-")
      expect(body).to include("Run: #{run_url}")
    end

    it "leads with the intro sentence when given" do
      gh, calls = fake_gh
      described_class.report(title: title, log: "x", repository: repository,
                             run_url: run_url, intro: "Concrete lead.", gh: gh)
      expect(calls[1][1]).to start_with("Concrete lead.\n")
    end

    it "keeps the last 200 lines of the log" do
      log = (1..250).map { |i| "line #{i}" }.join("\n")
      gh, calls = fake_gh
      described_class.report(title: title, log: log, repository: repository,
                             run_url: run_url, gh: gh)
      body = calls[1][1]
      expect(body).to include("line 51\n")
      expect(body).not_to include("line 50\n")
      expect(body).to include("line 250")
    end

    it "raises when gh fails" do
      gh, = fake_gh(ok: false, err: "HTTP 403")
      expect do
        described_class.report(title: title, log: "x", repository: repository,
                               run_url: run_url, gh: gh)
      end.to raise_error(described_class::Error, /HTTP 403/)
    end
  end

  describe "the CLI" do
    def run_cli(dir, issues:)
      bin = File.join(dir, "bin")
      Dir.mkdir bin
      gh_path = File.join(bin, "gh")
      File.write(gh_path, <<~SH)
        #!/bin/sh
        printf '%s\\n' "$*" >> "$GH_CALLS"
        case "$1 $2" in
          "issue list") echo "${GH_ISSUES:-[]}" ;;
          *) cat > "$GH_STDIN" ;;
        esac
      SH
      File.chmod 0o755, gh_path
      calls = File.join(dir, "calls.txt")
      stdin = File.join(dir, "stdin.txt")
      script = File.expand_path("../../tasks/grammar_nightly_report.rb", __dir__)
      env = {
        "PATH" => "#{bin}:#{ENV.fetch('PATH')}",
        "GH_CALLS" => calls, "GH_STDIN" => stdin,
        "GH_ISSUES" => JSON.generate(issues),
        "GITHUB_REPOSITORY" => repository,
        "GITHUB_SERVER_URL" => "https://github.com",
        "GITHUB_RUN_ID" => "999",
      }
      out, err, status = Open3.capture3(env, RbConfig.ruby, script,
                                        title, File.join(dir, "compile.log"))
      [out, err, status, calls, stdin]
    end

    it "comments on the open issue through the gh on PATH",
       skip: (Gem.win_platform? && "the fake gh is a POSIX shell script") do
      Dir.mktmpdir do |dir|
        File.write File.join(dir, "compile.log"), "compile error line\n"
        out, err, status, calls, stdin = run_cli(
          dir, issues: [{ "number" => 7, "title" => title }]
        )
        expect(status.success?).to be(true), err
        expect(out).to include("commented issue")
        expect(File.read(calls).lines.map(&:strip)).to eq [
          "issue list --repo relaton/relaton --state open --limit 100 " \
          "--json number,title",
          "issue comment 7 --repo relaton/relaton --body-file -",
        ]
        body = File.read(stdin)
        expect(body).to include("Run: https://github.com/relaton/relaton/actions/runs/999")
        expect(body).to include("compile error line")
      end
    end

    it "opens an issue through the gh on PATH when none is open",
       skip: (Gem.win_platform? && "the fake gh is a POSIX shell script") do
      Dir.mktmpdir do |dir|
        File.write File.join(dir, "compile.log"), "compile error line\n"
        out, err, status, calls, stdin = run_cli(dir, issues: [])
        expect(status.success?).to be(true), err
        expect(out).to include("created issue")
        expect(File.read(calls).lines.map(&:strip)).to eq [
          "issue list --repo relaton/relaton --state open --limit 100 " \
          "--json number,title",
          "issue create --repo relaton/relaton --title #{title} " \
          "--body-file -",
        ]
        expect(File.read(stdin)).to include("compile error line")
      end
    end
  end
end
