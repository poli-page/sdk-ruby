# frozen_string_literal: true

# The pages below hold no Ruby of their own: a docs page embeds a file of
# `examples/`, and the README, which GitHub renders as is and so cannot include
# a file, holds a copy under an `<!-- example: <file> -->` marker. Those files
# run in spec/contract/examples_spec.rb.
module DocsSnippets
  ROOT = File.expand_path("..", __dir__)

  PAGES = %w[
    concepts/authentication concepts/configuration concepts/output-handling concepts/render-modes
    getting-started/install getting-started/quick-start production/cancellation production/errors
    production/observability production/retries-and-idempotency
  ].map { |slug| "docs/src/content/docs/#{slug}.mdx" }.freeze

  # Every line a shell, JSON or YAML fence may hold; comments are free.
  ALLOWED_LINES = {
    "sh" => ["bundle install", "gem install poli-page", "ruby examples/demo.rb"],
    "bash" => [
      "bundle install",
      "gem install poli-page",
      "export POLI_PAGE_API_KEY=pp_sandbox_x   # replace with your full key"
    ],
    "json" => [],
    "yaml" => []
  }.freeze

  MARKER = /[ \t]*<!-- example: (?<file>\S+) -->\n/

  # What follows the language (a title, line markers) is not part of it.
  FENCE = /^(?:#{MARKER})?(?<indent>[ \t]*)```[ \t]*(?<lang>[\w+-]*)[^\n]*\n(?<body>.*?)^[ \t]*```[ \t]*$/m

  module_function

  def read(path)
    File.read(File.join(ROOT, path), encoding: "utf-8")
  end

  def fences(page)
    fences_in(read(page))
  end

  def fences_in(source)
    source.to_enum(:scan, FENCE).map { Regexp.last_match }
  end

  def unknown_lines(fence)
    lines = fence[:body].lines.map(&:strip).reject { |line| line.empty? || line.start_with?("#") }
    lines - ALLOWED_LINES.fetch(fence[:lang])
  end
end

RSpec.describe PoliPage do
  {
    "a language alone" => "```ruby\nputs 1\n```\n",
    "a title after the language" => "```ruby title=\"app.rb\"\nputs 1\n```\n",
    "line markers against the language" => "```ruby{1}\nputs 1\n```\n",
    "line markers after the language" => "```ruby {2}\nputs 1\n```\n",
    "a space before the language" => "``` ruby\nputs 1\n```\n",
    "spaces after the closing fence" => "```ruby\nputs 1\n```  \n"
  }.each do |form, source|
    it "sees a Ruby fence with #{form}" do
      fences = DocsSnippets.fences_in(source)

      expect(fences.map { |fence| [fence[:lang], fence[:body]] }).to eq([["ruby", "puts 1\n"]])
    end
  end

  ["README.md", *DocsSnippets::PAGES].each do |page|
    it "#{page} holds only allow-listed lines in its shell, JSON and YAML fences" do
      others = DocsSnippets.fences(page).reject { |fence| %w[ruby text].include?(fence[:lang]) }

      expect(others.flat_map { |fence| DocsSnippets.unknown_lines(fence) }).to eq([])
    end
  end

  it "keeps every Ruby fence of the README equal to the example file it names" do
    ruby = DocsSnippets.fences("README.md").select { |fence| fence[:lang] == "ruby" }

    expect(ruby).not_to be_empty
    ruby.each do |fence|
      expect(fence[:file]).not_to be_nil, "a Ruby fence has no example marker:\n#{fence[:body]}"
      expect(fence[:body].gsub(/^#{fence[:indent]}/, "")).to eq(DocsSnippets.read(fence[:file])),
                                                             "the README copy of #{fence[:file]} differs from it"
    end
  end

  DocsSnippets::PAGES.each do |page|
    it "#{page} embeds example files instead of Ruby fences" do
      source = DocsSnippets.read(page)
      imports = source.scan(%r{^import (\w+) from '@(examples/\S+)\?raw';$})

      expect(DocsSnippets.fences(page).map { |fence| fence[:lang] }).not_to include("ruby")
      expect(imports).not_to be_empty
      imports.each do |name, file|
        expect(File).to exist(File.join(DocsSnippets::ROOT, file))
        expect(source).to include(%(<Code code={#{name}} lang="ruby" />))
      end
    end
  end

  it "has no file in examples/docs/ that no page shows" do
    shown = ["README.md", *DocsSnippets::PAGES].map { |page| DocsSnippets.read(page) }.join
    orphans = Dir.glob("examples/docs/*.rb", base: DocsSnippets::ROOT).reject do |file|
      shown.include?("<!-- example: #{file} -->") || shown.include?("@#{file}?raw")
    end

    expect(orphans).to eq([])
  end
end
