# frozen_string_literal: true

# Coverage runs on Ruby >= 3.3 only: the Gemfile does not install simplecov on 3.2.
if RUBY_VERSION >= "3.3"
  require "simplecov"
  require "simplecov-lcov"

  # Emit both the HTML report (for local inspection) and a single LCOV file
  # (consumed by the Codecov uploader in CI).
  SimpleCov::Formatter::LcovFormatter.config do |c|
    c.report_with_single_file = true
    c.single_report_path = "coverage/lcov.info"
  end

  # Assign the array of formatter classes directly; SimpleCov wraps them in a
  # MultiFormatter internally. (Passing MultiFormatter.new([...]) yourself breaks
  # on simplecov >= 1.0, where .new returns a Class the formatters= setter then
  # calls .empty? on. The array form works on both 0.x and 1.x.)
  SimpleCov.formatters = [
    SimpleCov::Formatter::HTMLFormatter,
    SimpleCov::Formatter::LcovFormatter
  ]

  SimpleCov.start do
    add_filter "/spec/"
    # The docs extractor is not the library either.
    add_filter "/scripts/"
    # The doc examples are not the library, and each `load` of one resets its counts.
    add_filter "/examples/"
    enable_coverage :branch

    # Coverage gate — keep CI honest. Internal seams shift over time; the
    # public surface stays well above these floors. Bump them up when the
    # measured coverage justifies it. Override locally by exporting
    # `SIMPLECOV_NO_FAIL=1` (e.g. when iterating on a single spec file).
    minimum_coverage line: 90, branch: 75 unless ENV["SIMPLECOV_NO_FAIL"] == "1"
  end
end

require "webmock/rspec"
WebMock.disable_net_connect!(allow_localhost: true)

require "poli_page"
require_relative "support/document_descriptor_json"

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.example_status_persistence_file_path = "spec/examples.txt"
  config.disable_monkey_patching!
  config.warnings = true
  config.order = :random
  Kernel.srand config.seed
end
