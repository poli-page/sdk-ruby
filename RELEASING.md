# Releasing

## Versions

`poli-page` shares its major.minor with the Poli Page API: SDK `0.15.x`
talks to API `0.15`, passes the
[API contract](https://github.com/poli-page/api-contract) `v0.15.0`, and is
released once the API runs that version. Patch numbers are free: a fix to
the SDK alone is a patch, whatever the API's patch. A change of the API
contract, a new SDK feature and a raise of the minimum Ruby version are each
a minor. The SDK may skip minors when it has nothing to ship for one. Both
`scripts/release.sh` and the release workflow refuse a tag whose
major.minor differs from the contract version pinned in
`api-contract.pin`.

`lib/poli_page/version.rb` on main carries the version of the next release,
so that a commit of main installs with it. The first change after a release
moves it to the next patch, and a change that moves `api-contract.pin` to a
new minor moves it to that minor. `Gemfile.lock` follows (`bundle install`).

A release that removes a public symbol of the last one (a class, a method, a
constant) takes a major bump, or a minor one while on 0.x.
`PoliPage::Internal` and what is marked `@api private` are not public.
`scripts/check-contract-version.sh` refuses it otherwise.

## Steps

How a release is cut, from the local pre-flight to the RubyGems approval,
is in [CONTRIBUTING.md](CONTRIBUTING.md#releasing).
