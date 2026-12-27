# frozen_string_literal: true

require "open3"

# A throwaway git repository for the specs that install or compare commits.
module GitFixture
  CONFIG = %w[-c user.name=spec -c user.email=spec@example.com -c commit.gpgsign=false -c tag.gpgsign=false].freeze

  # A git hook exports GIT_DIR and the like, which win over chdir. A spec that runs
  # git, itself or through a child, unsets them, so that the pre-push hook's run
  # never writes to the repository being pushed.
  NO_REPOSITORY = Open3.capture2("git", "rev-parse", "--local-env-vars").first.split.to_h { |name| [name, nil] }.freeze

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
    output, status = Open3.capture2e(NO_REPOSITORY, "git", *CONFIG, *arguments, chdir: dir)
    raise "git #{arguments.join(" ")} failed: #{output}" unless status.success?

    output
  end
end
