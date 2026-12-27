# frozen_string_literal: true

require "fileutils"
require "tmpdir"

require_relative "support/git_fixture"

RSpec.describe GitFixture do
  # The pre-push hook runs the specs, and git exports GIT_DIR to the hook of a linked worktree.
  it "commits to its own directory when a hook exported GIT_DIR" do
    Dir.mktmpdir("poli-page-fixture-") do |dir|
      pushed, own = %w[pushed own].map { |name| FileUtils.mkdir(File.join(dir, name)).first }
      head = described_class.commit(pushed)
      was = ENV.fetch("GIT_DIR", nil)
      begin
        ENV["GIT_DIR"] = File.join(pushed, ".git")
        described_class.commit(own, tags: ["v1.0.0"])
      ensure
        ENV["GIT_DIR"] = was
      end

      expect(described_class.git(pushed, "log", "--all", "--format=%H").split).to eq([head])
      expect(described_class.git(own, "tag")).to eq("v1.0.0\n")
    end
  end
end
