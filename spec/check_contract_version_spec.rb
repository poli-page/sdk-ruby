# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

require_relative "support/git_fixture"

# Local stand-ins for the contract and the SDK repositories, and a checkout that
# releases against them.
module ReleaseFixture
  SCRIPT = File.expand_path("../scripts/check-contract-version.sh", __dir__)

  module_function

  # Runs the script for `version` in a checkout whose lib/ is `current`, the
  # earlier releases being `released` ({ tag => lib }).
  def check(version, released:, current:)
    Dir.mktmpdir("poli-page-release-") do |dir|
      pin = contract(File.join(dir, "contract"), "v#{version[/\A\d+\.\d+/]}.0")
      released.each do |tag, source|
        write(dir, "sdk/lib/poli_page.rb", source)
        GitFixture.commit(File.join(dir, "sdk"), tags: [tag])
      end
      run(checkout(File.join(dir, "checkout"), pin, current), version,
          "API_CONTRACT_REMOTE" => File.join(dir, "contract"), "SDK_REMOTE" => File.join(dir, "sdk"))
    end
  end

  def write(dir, path, content)
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), content)
  end

  # The sha of the contract commit that carries `tag`.
  def contract(dir, tag)
    write(dir, "contract.json", "{}")
    GitFixture.commit(dir, tags: [tag])
  end

  def checkout(dir, pin, library)
    write(dir, "api-contract.pin", "#{pin} v0.0.0\n")
    write(dir, "lib/poli_page.rb", library)
    FileUtils.mkdir(File.join(dir, "scripts"))
    FileUtils.cp(SCRIPT, File.join(dir, "scripts"))
    dir
  end

  def run(checkout, version, env)
    script = File.join(checkout, "scripts", File.basename(SCRIPT))
    Open3.capture2e(GitFixture::NO_REPOSITORY.merge(env), "bash", script, version)
  end
end

# A release that removes a public symbol of the last one needs a breaking version
# bump. The release workflow runs the script on Linux.
RSpec.describe PoliPage, skip: Gem.win_platform? && "a bash script" do
  let(:library) do
    <<~RUBY
      module PoliPage
        LIMIT = 1
        module Internal
          HIDDEN = 1
          module Fetch
            def fetch_bytes = nil
          end
        end
        class Widget
          include Internal::Fetch
          def spin = nil
          def execute_get = nil
          def self.from_wire = nil
        end
        Event = Data.define(:method)
        def self.build = nil
      end
    RUBY
  end

  {
    "a method" => ["def spin = nil", "", "PoliPage::Widget#spin"],
    "a method, made private" => ["def spin", "private def spin", "PoliPage::Widget#spin"],
    "a module method" => ["def self.build = nil", "", "PoliPage.build"],
    "a constant" => ["LIMIT = 1", "", "PoliPage::LIMIT"],
    "an attribute named like a method of Object" => ["(:method)", "", "PoliPage::Event#method"]
  }.each do |what, (from, to, symbol)|
    it "refuses a patch release that removes #{what}" do
      current = library.sub(from, to)
      output, status = ReleaseFixture.check("0.19.1", released: { "v0.19.0" => library }, current: current)

      expect(status).not_to be_success
      expect(output).to include("removes public symbols of v0.19.0", symbol)
    end
  end

  {
    "a patch release that only adds" => ["0.19.0", "0.19.1", "LIMIT = 1", "LIMIT = 1\n  MORE = 2"],
    "a patch release that removes an internal symbol" => ["0.19.0", "0.19.1", "HIDDEN = 1", ""],
    "a patch release that removes an internal mixin's method" => ["0.19.0", "0.19.1", "def fetch_bytes = nil", ""],
    "a patch release that removes an `@api private` method" => ["0.19.0", "0.19.1", "def execute_get = nil", ""],
    "a patch release that removes a private-API class method" => ["0.19.0", "0.19.1", "def self.from_wire = nil", ""],
    "a 0.x minor release that removes" => ["0.19.0", "0.29.0", "LIMIT = 1", ""],
    "a major release that removes" => ["1.2.0", "2.0.0", "LIMIT = 1", ""]
  }.each do |what, (last, version, from, to)|
    it "accepts #{what}" do
      current = library.sub(from, to)
      output, status = ReleaseFixture.check(version, released: { "v#{last}" => library }, current: current)

      expect(status).to be_success, output
    end
  end

  it "refuses a minor release that removes, from 1.0 on" do
    current = library.sub("LIMIT = 1", "")
    output, status = ReleaseFixture.check("1.3.0", released: { "v1.2.0" => library }, current: current)

    expect(status).not_to be_success
    expect(output).to include("removes public symbols of v1.2.0", "PoliPage::LIMIT")
  end

  # The release workflow runs on the pushed tag, so the release's own is there.
  it "compares with the release before, not with the release's own tag or a later one" do
    smaller = library.sub("LIMIT = 1", "")
    released = { "v0.19.0" => library, "v0.19.1" => smaller, "v0.20.0" => smaller }

    output, status = ReleaseFixture.check("0.19.1", released: released, current: smaller)

    expect(status).not_to be_success
    expect(output).to include("removes public symbols of v0.19.0")
  end

  it "accepts the first release" do
    output, status = ReleaseFixture.check("0.19.0", released: { "v0.19.0" => library }, current: library)

    expect(status).to be_success
    expect(output).to include("no release before v0.19.0")
  end
end
