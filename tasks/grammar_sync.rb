# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"
require "open3"
require "tmpdir"
require "uri"

module GrammarSync
  class Error < StandardError; end

  GRAMMAR_DIR = File.expand_path("../grammar", __dir__)
  UPSTREAM_FILE = File.join(GRAMMAR_DIR, "UPSTREAM")
  MODELS_REPOSITORY = "https://github.com/relaton/relaton-models.git"
  TRANG_URL = "https://repo1.maven.org/maven2/org/relaxng/trang/20220510/trang-20220510.jar"
  TRANG_SHA256 =
    "62a74ac49f8a9e2bd9dada99701f4fe3f28a49182adb67664998354d0e95dd90"
  MODULES_WITHOUT_FLAVOR = %w[citation].freeze
  MAX_PARALLEL_CONVERSIONS = 4
  ENV_WITHOUT_CALLER_REPOSITORY = %w[
    GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_PREFIX
  ].to_h { |name| [name, nil] }.freeze

  class << self
    def sync(commit: pinned_commit)
      with_generated_grammars(commit) do |generated_dir, _sha|
        replace_grammars(generated_dir, GRAMMAR_DIR)
      end
    end

    def check(commit: pinned_commit)
      with_generated_grammars(commit) do |generated_dir, _sha|
        drift(generated_dir, GRAMMAR_DIR)
      end
    end

    # Compile a relaton-models commit into +dir+ without touching grammar/,
    # and return the commit SHA that was compiled. The default commit is the
    # head of upstream main: the nightly job compiles it and runs the suites
    # against the result (relaton/relaton#891).
    #
    # @param commit [String] a commit SHA or branch name of relaton-models
    # @param dir [String] the directory to write the generated .rng files to
    # @return [String] the commit SHA compiled
    def generate(commit: "main", dir:)
      resolved = nil
      with_generated_grammars(commit) do |generated_dir, sha|
        resolved = sha
        FileUtils.mkdir_p dir
        FileUtils.cp Dir["#{generated_dir}/*.rng"], dir
      end
      resolved
    end

    def pinned_commit(path = UPSTREAM_FILE)
      commit = File.read(path).strip
      return commit if commit.match?(/\A\h{40}\z/)

      raise Error, "#{path} must contain a full commit SHA, " \
                   "not #{commit.inspect}"
    end

    def prepare_sources(models_dir, build_dir)
      FileUtils.mkdir_p build_dir
      FileUtils.cp Dir["#{models_dir}/relaton/grammars/*.rnc"], build_dir
      FileUtils.cp "#{models_dir}/basicdoc/grammars/basicdoc.rnc", build_dir
      FileUtils.cp_r "#{models_dir}/basicdoc/grammars/mathml", build_dir
      flavor_grammars(models_dir).each do |path|
        FileUtils.cp path, build_dir
        write_compile_wrapper File.basename(path, ".rnc"), build_dir
      end
    end

    def verify_checksum(jar)
      checksum = Digest::SHA256.hexdigest(jar)
      return if checksum == TRANG_SHA256

      raise Error, "the checksum of #{TRANG_URL} is #{checksum}, " \
                   "but the pinned checksum is #{TRANG_SHA256}"
    end

    def run_command(*command)
      capture_command(*command)
      nil
    end

    def capture_command(*command)
      output, status = Open3.capture2e(ENV_WITHOUT_CALLER_REPOSITORY,
                                       *command)
      unless status.success?
        raise Error, "`#{command.join(' ')}` failed:\n#{output}"
      end

      output.strip
    rescue Errno::ENOENT
      raise Error, "#{command.first} is not installed, " \
                   "and the grammar tasks need it"
    end

    def drift(generated_dir, committed_dir)
      generated = grammar_names(generated_dir)
      committed = grammar_names(committed_dir)
      changed = (generated & committed).reject do |name|
        FileUtils.identical?(File.join(generated_dir, name),
                             File.join(committed_dir, name))
      end
      { "changed" => changed, "missing" => generated - committed,
        "extra" => committed - generated }.reject { |_, names| names.empty? }
    end

    def replace_grammars(generated_dir, committed_dir)
      FileUtils.rm Dir["#{committed_dir}/*.rng"]
      FileUtils.cp Dir["#{generated_dir}/*.rng"], committed_dir
    end

    private

    def with_generated_grammars(commit)
      Dir.mktmpdir("relaton-grammar") do |work_dir|
        models_dir, build_dir, generated_dir =
          %w[models build generated].map { |name| File.join(work_dir, name) }
        sha = fetch_models commit, models_dir
        prepare_sources models_dir, build_dir
        convert_grammars build_dir, generated_dir, download_trang(work_dir)
        yield generated_dir, sha
      end
    end

    def fetch_models(commit, models_dir)
      git = ["git", "-C", models_dir]
      run_command "git", "init", "--quiet", models_dir
      run_command(*git, "fetch", "--quiet", "--depth", "1",
                  MODELS_REPOSITORY, commit)
      run_command(*git, "checkout", "--quiet", "FETCH_HEAD")
      sha = capture_command(*git, "rev-parse", "HEAD")
      run_command(*git, "submodule", "--quiet", "update", "--init",
                  "--depth", "1", "basicdoc")
      sha
    end

    def flavor_grammars(models_dir)
      Dir["#{models_dir}/*/grammars/relaton-*.rnc"].reject do |path|
        MODULES_WITHOUT_FLAVOR.include? path.delete_prefix("#{models_dir}/")
          .split("/").first
      end
    end

    def write_compile_wrapper(grammar, build_dir)
      File.write File.join(build_dir, "#{grammar}-compile.rnc"), <<~RNC
        include "basicdoc.rnc"
        include "#{grammar}.rnc"
        start = bibitem | bibdata
      RNC
    end

    def download_trang(work_dir)
      response = Net::HTTP.get_response(URI(TRANG_URL))
      unless response.is_a?(Net::HTTPSuccess)
        raise Error, "HTTP #{response.code} from #{TRANG_URL}"
      end

      verify_checksum response.body
      File.join(work_dir, "trang.jar").tap do |path|
        File.binwrite path, response.body
      end
    end

    def convert_grammars(build_dir, generated_dir, trang)
      FileUtils.mkdir_p generated_dir
      wrappers = Dir["#{build_dir}/*-compile.rnc"]
      wrappers.each_slice(MAX_PARALLEL_CONVERSIONS) do |batch|
        batch.map { |wrapper| start_conversion(wrapper, trang) }
          .each { |conversion| FileUtils.cp conversion.value, generated_dir }
      end
    end

    def start_conversion(wrapper, trang)
      Thread.new do
        Thread.current.report_on_exception = false
        convert_grammar(wrapper, trang)
      end
    end

    def convert_grammar(wrapper, trang)
      output_dir = wrapper.delete_suffix(".rnc")
      FileUtils.mkdir_p output_dir
      run_command "java", "-jar", trang, wrapper,
                  File.join(output_dir, "#{File.basename(output_dir)}.rng")
      Dir["#{output_dir}/*.rng"]
    end

    def grammar_names(dir)
      Dir.glob("*.rng", base: dir).sort
    end
  end
end
