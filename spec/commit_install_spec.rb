# frozen_string_literal: true

require "bundler"
require "fileutils"
require "open3"
require "tmpdir"

require_relative "support/git_fixture"

# A consumer's bundle that installs the SDK from a commit of a copy of this
# checkout, outside this repository's own bundle.
module CommitInstall
  ROOT = File.expand_path("..", __dir__)

  module_function

  # Installs into `dir` and returns the sha its Gemfile names.
  def bundle(dir)
    sdk = File.join(dir, "sdk")
    FileUtils.mkdir(sdk)
    FileUtils.cp_r(%w[poli-page.gemspec lib].map { |path| File.join(ROOT, path) }, sdk)
    ref = GitFixture.commit(sdk)
    File.write(File.join(dir, "Gemfile"), <<~GEMFILE)
      source "https://rubygems.org"
      gem "poli-page", git: #{sdk.inspect}, ref: "#{ref}"
    GEMFILE
    ruby(dir, "-S", "bundle", "install", "--quiet")
    ref
  end

  def ruby(dir, *arguments)
    env = GitFixture::NO_REPOSITORY.merge("BUNDLE_GEMFILE" => File.join(dir, "Gemfile"),
                                          "BUNDLE_PATH" => File.join(dir, "gems"))
    output, status = Bundler.with_unbundled_env { Open3.capture2e(env, Gem.ruby, *arguments, chdir: dir) }
    raise "ruby #{arguments.join(" ")} failed: #{output}" unless status.success?

    output
  end
end

# An integration can install the SDK from a commit of main, ahead of its
# release, so main carries the version of the next release.
RSpec.describe PoliPage do
  # A release shares its major.minor with the API contract it passes.
  it "carries the major.minor of the pinned API contract" do
    pinned = File.read(File.join(CommitInstall::ROOT, "api-contract.pin"))[/\A\h{40} v(\d+\.\d+)\./, 1]

    expect(PoliPage::VERSION).to start_with("#{pinned}.")
  end

  it "gives the gem and PoliPage::VERSION that version" do
    Dir.mktmpdir("poli-page-install-") do |dir|
      ref = CommitInstall.bundle(dir)
      installed = CommitInstall.ruby(dir, "-e", <<~RUBY)
        require "bundler/setup"
        require "poli_page"
        spec = Gem.loaded_specs.fetch("poli-page")
        print spec.version, " ", PoliPage::VERSION, " ", spec.source.revision
      RUBY

      expect(installed.split.last(3)).to eq([PoliPage::VERSION, PoliPage::VERSION, ref])
    end
  end
end
