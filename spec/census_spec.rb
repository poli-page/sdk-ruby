# frozen_string_literal: true

require_relative "support/census"

RSpec.describe PoliPageCensus do
  # raw.githubusercontent.com answered 503 for longer than curl's default backoff waits.
  it "keeps retrying the census download for at least a minute" do
    commands = []
    allow(described_class).to receive(:system) { |*command, **| commands << command }

    Dir.mktmpdir { |dir| described_class.download(dir) }

    expect(commands.size).to eq(described_class::FILES.size)
    commands.each do |command|
      options = command.each_cons(2).to_h
      waited = Integer(options.fetch("--retry")) * Integer(options.fetch("--retry-delay", 0))
      expect([waited, Integer(options.fetch("--retry-max-time", 0))]).to all(be >= 60)
    end
  end
end
