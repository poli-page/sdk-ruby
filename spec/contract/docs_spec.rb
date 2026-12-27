# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"

require_relative "../../scripts/extract-api/pinned"

# The contract repository's docs check (`check-consumer.py docs`) on the
# reference the extractor builds: every method has a page and an example and is
# in the README, every API code is on the errors page, and a moved pin is in the
# CHANGELOG. Needs POLI_CONTRACT, curl, Python 3 and the network.
module DocsCoverage
  ROOT = File.expand_path("../..", __dir__)

  module_function

  def run(env, *command)
    output, status = Open3.capture2e(env, *command, chdir: ROOT)
    raise "#{command.join(" ")} failed:\n#{output}" unless status.success?

    output
  end

  def check(dir)
    script = File.join(dir, "check-consumer.py")
    PinnedContract.download("check-consumer.py", script)
    env = { "POLI_CONTRACT" => File.expand_path(ENV.fetch("POLI_CONTRACT")), "PYTHONUTF8" => "1" }
    python = Gem.win_platform? ? "python" : "python3"
    Open3.capture2e(env.merge(history(dir)), python, script, "docs", chdir: ROOT)
  end

  # The check reads the last release from the history and the tags, which a CI
  # checkout does not have: they are fetched into a repository of their own.
  def history(dir)
    return {} unless run({}, "git", "rev-parse", "--is-shallow-repository").strip == "true"

    git_dir = File.join(dir, "history.git")
    head = run({}, "git", "rev-parse", "HEAD").strip
    origin = run({}, "git", "remote", "get-url", "origin").strip
    run({}, "git", "init", "--quiet", "--bare", git_dir)
    run({}, "git", "--git-dir", git_dir, "fetch", "--quiet", "--tags", origin, head)
    run({}, "git", "--git-dir", git_dir, "update-ref", "--no-deref", "HEAD", head)
    { "GIT_DIR" => git_dir }
  end
end

RSpec.describe PoliPage::Client do
  describe "documentation coverage" do
    it "passes the contract's docs check on the generated reference" do
      DocsCoverage.run({}, RbConfig.ruby, "scripts/extract-api/main.rb")

      Dir.mktmpdir("poli-page-docs-") do |dir|
        output, status = DocsCoverage.check(dir)

        expect(output).to eq("")
        expect(status).to be_success
      end
    end
  end
end
