#!/usr/bin/env bash
# scripts/check-contract-version.sh — the release's major.minor must be the
# pinned API contract's, and a release that removes a public symbol must be a
# breaking bump.
#
# Usage: scripts/check-contract-version.sh X.Y.Z   (or vX.Y.Z, or a prerelease)
#
# The SDK shares its major.minor with the Poli Page API, so a release X.Y.z
# must pass the API contract X.Y. This reads the contract commit pinned in
# api-contract.pin (never its `vX.Y.Z` label), lists the contract
# repository's tags, and
# fails unless that commit carries a stable tag vX.Y.Z with the release's
# major.minor. Patch numbers are free.
#
# It then compares the public symbols of lib/ with those of the last release, the
# newest vX.Y.Z tag of the SDK repository before this version, and fails when one
# is gone, unless the version bumps the major (the minor while on 0.x).
#
# Run by scripts/release.sh and by the release workflow. API_CONTRACT_REMOTE and
# SDK_REMOTE override the two repositories (to test against local ones).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REMOTE="${API_CONTRACT_REMOTE:-https://github.com/poli-page/api-contract.git}"
SDK_REMOTE="${SDK_REMOTE:-https://github.com/poli-page/sdk-ruby.git}"

fail() { echo "check-contract-version: $1" >&2; exit 1; }

# What a release raises when it may break: X of X.Y.Z, or 0.Y while on 0.x.
breaking_part() {
  local major minor
  IFS=. read -r major minor _ <<<"$1"
  if [ "$major" = 0 ]; then echo "0.$minor"; else echo "$major"; fi
}

# Prints the public symbols of the release tagged $1 that lib/ no longer has:
# constants, and methods as `Const#name` or `Const.name`. PoliPage::Internal, the
# methods its mixins give, and the `@api private` ones are not public. RUBYOPT is unset so that a bundle does not load this checkout too.
removed_symbols() {
  env -u RUBYOPT -u RUBYLIB ruby - "$SDK_REMOTE" "$1" "$REPO_ROOT/lib" <<'RUBY'
require "open3"
require "rbconfig"
require "tmpdir"

# Run in a process of its own for each library: their constants share names.
LIST = <<~'LIST_SYMBOLS'
  require File.expand_path("poli_page", ARGV.fetch(0))

  # Public to Ruby but `@api private` in lib/, which reflection cannot see.
  PRIVATE_API = %i[execute_delete execute_get execute_get_raw execute_post execute_post_raw from_wire].freeze

  # The public methods of `type`, those of every `base` and of Internal left out.
  def methods_of(type, base)
    own = (type.ancestors - base.ancestors).reject { |each| each.name.to_s.start_with?("PoliPage::Internal::") }
    (own.flat_map { |each| each.public_instance_methods(false) } & type.public_instance_methods) - PRIVATE_API
  end

  def symbols(value, path)
    return [path] unless value.is_a?(Module) && value.name.to_s.match?(/\APoliPage(::|\z)/)

    names = value.constants - (value == PoliPage ? [:Internal] : [])
    [path,
     *methods_of(value, Object).map { |name| "#{path}##{name}" },
     *methods_of(value.singleton_class, value.class).map { |name| "#{path}.#{name}" },
     *names.flat_map { |name| symbols(value.const_get(name), "#{path}::#{name}") }]
  end

  puts symbols(PoliPage, "PoliPage")
LIST_SYMBOLS

def public_symbols(lib)
  output, status = Open3.capture2(RbConfig.ruby, "-e", LIST, lib)
  abort "cannot load the library in #{lib}" unless status.success?
  output.lines(chomp: true)
end

remote, tag, lib = ARGV
Dir.mktmpdir do |dir|
  cloned = system("git", "-c", "advice.detachedHead=false", "clone", "--quiet", "--depth", "1",
                  "--branch", tag, remote, dir)
  abort "cannot fetch #{tag} from #{remote}" unless cloned
  puts (public_symbols(File.join(dir, "lib")) - public_symbols(lib)).sort
end
RUBY
}

[ "$#" -eq 1 ] || fail "usage: $(basename "$0") X.Y.Z"
version="${1#v}"
if ! [[ "$version" =~ ^([0-9]+)\.([0-9]+)\.[0-9]+(-[A-Za-z0-9.-]+)?$ ]]; then
  fail "release version '$1' is not X.Y.Z"
fi
release_minor="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
core="${version%%-*}"

# The first line of api-contract.pin: "<40-hex commit> vX.Y.Z", read by every workflow that runs the contract.
contract_sha="$(sed -n '1s/^\([0-9a-f]\{40\}\) v[0-9][0-9A-Za-z.-]*$/\1/p' "$REPO_ROOT/api-contract.pin" 2>/dev/null || true)"
[ -n "$contract_sha" ] || fail "api-contract.pin: the first line must be '<40-hex commit> vX.Y.Z'"

tags="$(git ls-remote --tags "$REMOTE")" || fail "cannot list the tags of $REMOTE"

# An annotated tag is listed twice: its own object, then `^{}` with the commit
# it points at. A lightweight tag is listed once, with its commit.
stable_tags="$(
  awk -v sha="$contract_sha" '$1 == sha { ref = $2; sub(/^refs\/tags\//, "", ref); sub(/\^\{\}$/, "", ref); print ref }' <<<"$tags" |
    grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -u -V || true
)"
short_sha="${contract_sha:0:8}"
if [ -z "$stable_tags" ]; then
  fail "release v$version needs the API contract v$release_minor.x, but the pinned contract commit $short_sha has no stable vX.Y.Z tag: pin a released contract"
fi

matched=""
while IFS= read -r tag; do
  if [[ "$tag" =~ ^v([0-9]+)\.([0-9]+)\. ]] && [ "${BASH_REMATCH[1]}.${BASH_REMATCH[2]}" = "$release_minor" ]; then
    matched="$tag"
    break
  fi
done <<<"$stable_tags"

if [ -z "$matched" ]; then
  pinned="$(tr '\n' ' ' <<<"$stable_tags" | sed 's/ $//')"
  # The newest of the commit's tags (one commit may carry two, for an unchanged
  # contract).
  [[ "$(tail -n 1 <<<"$stable_tags")" =~ ^v([0-9]+)\.([0-9]+)\. ]]
  fail "release v$version and the pinned API contract $pinned ($short_sha) differ in major.minor: pin the contract v$release_minor.x, or release v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.x"
fi
echo "API contract $matched ($short_sha) matches release v$version"

sdk_tags="$(git ls-remote --tags --refs "$SDK_REMOTE")" || fail "cannot list the tags of $SDK_REMOTE"
last="$(
  { sed -n 's|^.*refs/tags/v\([0-9]*\.[0-9]*\.[0-9]*\)$|\1|p' <<<"$sdk_tags"; echo "$core"; } |
    sort -u -V | awk -v core="$core" '$0 == core { exit } { last = $0 } END { print last }'
)"

if [ -z "$last" ]; then
  echo "no release before v$version: no public symbol to compare"
elif [ "$(breaking_part "$last")" != "$(breaking_part "$core")" ]; then
  echo "v$version is a breaking bump from v$last: it may remove public symbols"
else
  removed="$(removed_symbols "v$last")" || fail "cannot compare the public symbols with v$last"
  [ -z "$removed" ] || fail "release v$version removes public symbols of v$last, which takes a major bump (a minor one while on 0.x):
$removed"
  echo "v$version keeps every public symbol of v$last"
fi
