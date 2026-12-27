# frozen_string_literal: true

require "open3"

# A throwaway git repository for the specs that install or compare commits.
module GitFixture
  CONFIG = %w[-c user.name=spec -c user.email=spec@example.com -c commit.gpgsign=false -c tag.gpgsign=false].freeze

  module_function

  # Commits everything in `dir`, a repository or not yet one, gives the commit
  # each tag, and returns its sha.
  def commit(dir, tags: [])
    git(dir, "init", "--quiet")
    git(dir, "add", "--all")
    git(dir, "commit", "--quiet", "--allow-empty", "--message", "fixture")
    tags.each { |tag| git(dir, "tag", tag) }
    git(dir, "rev-parse", "HEAD").strip
  end

  def git(dir, *arguments)
    output, status = Open3.capture2e("git", *CONFIG, *arguments, chdir: dir)
    raise "git #{arguments.join(" ")} failed: #{output}" unless status.success?

    output
  end
end
