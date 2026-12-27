# frozen_string_literal: true

source "https://rubygems.org"

gemspec

group :development, :test do
  gem "bundler-audit", "~> 0.9.2", require: false
  # Pin transitive dep: parallel 2.0.0+ requires Ruby >= 3.3, but gemspec
  # supports Ruby >= 3.2, so the CI Ruby 3.2 job can't resolve the lockfile
  # without this cap. The 1.x line still supports Ruby >= 2.7.
  gem "parallel", "< 2.0", require: false
  gem "rake", "~> 13.2", require: false
  gem "rbs", "~> 4.1", require: false
  gem "rspec", "~> 3.13"
  gem "rubocop", "~> 1.93", require: false
  gem "rubocop-rspec", "~> 3.11", require: false
  # simplecov 1.3.3 fixes GHSA-22cm-mw22-5p4v, GHSA-4cj5-hmwx-r888 and
  # GHSA-v34c-wjr3-v6v9, and requires Ruby >= 3.3 while the gemspec supports
  # 3.2. Both gems stay in the lockfile and are not installed on 3.2, which
  # runs the specs without coverage (see spec/spec_helper.rb). The cap stays
  # below 1.4, which requires Ruby >= 3.4.
  install_if -> { RUBY_VERSION >= "3.3" } do
    gem "simplecov", "~> 1.3.3", require: false
    # Emits coverage/lcov.info for the Codecov uploader (CI step in
    # `.github/workflows/ci.yml`). The HTML report under coverage/ is still
    # produced for local inspection.
    gem "simplecov-lcov", "~> 0.8", require: false
  end
  gem "steep", "~> 2.0", require: false
  gem "vcr", "~> 6.4"
  gem "webmock", "~> 4.1"
  gem "yard", "~> 0.9.46", require: false
end
