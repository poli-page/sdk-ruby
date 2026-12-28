# Contributing to `poli-page`

Thanks for your interest. A few short rules:

## Working method

We use **TDD**: write a failing spec first, then the minimum code to pass.

The Node SDK (`@poli-page/sdk` at
[github.com/poli-page/sdk-node](https://github.com/poli-page/sdk-node)) is
the behavioural reference. When in doubt, port the Node test 1:1 and
preserve byte-for-byte behaviour parity.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org/):
`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`.

## Local development

```bash
bundle install
bundle exec rake          # rubocop + rbs validate + steep check + rspec (needs POLI_CONTRACT)
bundle exec rspec         # unit + API contract specs (needs POLI_CONTRACT, see below)
bundle exec rubocop       # lint
bundle exec steep check   # type-check against sig/*.rbs
bundle exec rbs validate  # validate sig/ syntax
bundle exec yard          # docs to doc/
bundle exec bundle-audit  # advisory scan
```

Run all of the above before pushing — `scripts/install-hooks.sh` writes a
`pre-push` hook that runs the same gates locally on every push.

```bash
./scripts/install-hooks.sh
```

## API contract tests

`spec/contract` checks the SDK against the
[Poli Page API contract](https://github.com/poli-page/api-contract): every
`sdk` case runs against a local mock server over real sockets, and compares
the requests, the `on_request` / `on_retry` events and the result with the
case. CI runs them against the contract version pinned in
`api-contract.pin`; the auto loop opens an issue for each new minor. To
run them locally, download that version's `contract.json` and point
`POLI_CONTRACT` at it:

```bash
curl -fsSLo /tmp/contract.json \
  https://raw.githubusercontent.com/poli-page/api-contract/<pinned sha>/contract.json
POLI_CONTRACT=/tmp/contract.json bundle exec rspec
```

The same run includes the census (`spec/support/census.rb`): it downloads the
contract repository's `census/census.py` at the pinned commit and fails when
the SDK that `surface.map` describes has a method, a parameter or an error
code the contract does not, or lacks one it has. It needs Python 3.9+, curl
and the network. The API's error codes go in `lib/poli_page/error_codes.rb`.

The reference pages (`scripts/extract-api/`) take their methods, params and
error codes from the same contract, through `surface.map`, and their types and
descriptions from YARD. `spec/contract/docs_spec.rb` builds them and runs the
contract repository's `check-consumer.py docs`. Without `POLI_CONTRACT`, the
extractor downloads the pinned contract itself.

Without `POLI_CONTRACT`, `bundle exec rspec` and `bundle exec rake` fail,
locally, in the `pre-push` hook and in CI. To run specs without it, name the
files or directory (`bundle exec rspec spec/poli_page`). Every case has to
pass: there is no skip list, and the last example compares the passed case
ids with the contract's.

## Integration tests

Integration tests hit the live API. They're skipped by default; opt in
with `INTEGRATION=1`:

```bash
export POLI_PAGE_API_KEY=pp_sandbox_...   # a sandbox key; the specs render getting-started/welcome
INTEGRATION=1 bundle exec rspec spec/integration
```

## Ruby examples in the docs

The Ruby snippets of the README and of the docs pages listed in
`spec/docs_snippets_spec.rb` are files of `examples/` (those written for the
docs are in `examples/docs/`). A docs page embeds the file with `?raw`; the
README holds a copy under an `<!-- example: <file> -->` marker, so edit the
file and its copy together. `spec/docs_snippets_spec.rb` checks the pages, and
`spec/contract/examples_spec.rb` runs every example against the contract's
answers (it needs `POLI_CONTRACT`).

## Adding a public method

1. Port the corresponding test from `sdk-node/tests/` into a new spec
   under `spec/poli_page/`. Watch it fail.
2. Implement the minimum to make it pass.
3. Add YARD `@param` / `@return` / `@raise` / `@example` blocks.
4. Add the matching RBS signature in `sig/poli_page/` and run
   `bundle exec steep check` and
   `SIMPLECOV_NO_FAIL=1 bundle exec rspec spec/signatures_spec.rb`, which
   fails when the method or one of its keywords is missing from `sig/`.
5. Update `README.md` (Methods table) and `CHANGELOG.md` (`[Unreleased]`).

## Releasing

How versions are numbered is in [RELEASING.md](RELEASING.md).

The release workflow (`.github/workflows/release.yml`) is the only thing
that publishes: it runs on a pushed `vX.Y.Z` tag, re-runs the gates, then
waits for a reviewer to approve the `rubygems-release` environment before
pushing to RubyGems via Trusted Publishing. No RubyGems credentials are
needed locally.

`scripts/release.sh` is the maintainer's local pre-flight: it requires
`main`, a clean tree, an unused tag and an API contract pin of the
version's major.minor, runs the full local CI suite and
builds the gem, then, after you confirm, creates and pushes the tag, which
starts the workflow. It never runs `gem push`. Use `--dry-run` to run
everything except the tag push.
