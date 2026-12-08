#!/bin/sh
# run_tests.sh - the itf-janet suite: one load cell per unit, the Janet floor
# cell and the fixture run. It acquires the pinned substrate from deps-pin.txt
# itself, so the suite needs no ambient module path. Enter the repository root
# and run it from anywhere.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
set -eu
cd "$(dirname "$0")"

# The substrate pin: url, tag, commit, module and sha256.
url=
tag=
commit=
module=
want=
if [ ! -f deps-pin.txt ]; then
  echo "DEPS: deps-pin.txt is missing"
  exit 1
fi
while read -r key value; do
  case "$key" in
    url) url="$value" ;;
    tag) tag="$value" ;;
    commit) commit="$value" ;;
    module) module="$value" ;;
    sha256) want="$value" ;;
  esac
done < deps-pin.txt
if [ -z "$url" ] || [ -z "$tag" ] || [ -z "$commit" ] || \
   [ -z "$module" ] || [ -z "$want" ]; then
  echo "DEPS: deps-pin.txt must carry url, tag, commit, module and sha256"
  exit 1
fi

DEPS_ROOT="$PWD/_build/deps"
module_path="$DEPS_ROOT/$module"

digest() {
  line=$(sha256sum "$1")
  printf '%s' "${line%% *}"
}

if [ -f "$module_path" ] && [ "$(digest "$module_path")" = "$want" ]; then
  echo "DEPS: $module at $tag is present and matches the pin"
else
  echo "DEPS: acquiring $module at $tag ($commit)"
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL -o "$tmp/deps.tar.gz" "$url/archive/$commit.tar.gz"
  tar -xzf "$tmp/deps.tar.gz" -C "$tmp"
  module_src=
  for candidate in "$tmp"/*/jennystats/json.janet; do
    if [ -f "$candidate" ]; then
      module_src="$candidate"
    fi
  done
  if [ -z "$module_src" ]; then
    echo "DEPS: the archive carries no jennystats/json.janet"
    exit 1
  fi
  mkdir -p "$DEPS_ROOT/jennystats"
  cp "$module_src" "$module_path"
  got=$(digest "$module_path")
  if [ "$got" != "$want" ]; then
    echo "DEPS: PIN FAIL $module stated=$want measured=$got"
    rm -f "$module_path"
    exit 1
  fi
  echo "DEPS: $module at $tag matches the pin"
fi

# The pinned substrate leads the module path. Any ambient path stays behind it,
# so the suite never depends on one and the corpus binding can still use the
# house modules when its checkout is named.
export JANET_PATH="$DEPS_ROOT${JANET_PATH:+:$JANET_PATH}"

fail=0
for cell in tests/smoke-floor.janet tests/smoke-value.janet \
            tests/smoke-refusal.janet tests/smoke-substrate.janet \
            tests/smoke-reader.janet tests/smoke-writer.janet \
            tests/fixture-run.janet; do
  if ! janet "$cell"; then
    fail=1
  fi
done

if [ -n "${ITF_CORPUS_ROOT:-}" ]; then
  if ! janet tests/corpus-bind.janet "$ITF_CORPUS_ROOT"; then
    fail=1
  fi
else
  echo "CORPUS SKIP: ITF_CORPUS_ROOT is unset; the corpus binding did not run"
fi

if [ -n "${ITF_OCAML_ROOT:-}" ]; then
  if ! janet scripts/family-pin-check.janet "$ITF_OCAML_ROOT"; then
    fail=1
  fi
  if ! janet scripts/family-refusal-probes.janet "$ITF_OCAML_ROOT"; then
    fail=1
  fi
else
  echo "FAMILY SKIP: ITF_OCAML_ROOT is unset; the family binding did not run"
fi

# The interop block runs the harness on every commit. The harness's Tier A
# conformance cell runs before its gate, and the harness prints INTEROP SKIP
# when a gate variable is unset, so the published suite stays offline.
if ! janet tests/interop.janet; then
  fail=1
fi

if [ "$fail" -eq 0 ]; then
  echo "RESULT: pass"
  echo "RUN TESTS END-MARKER"
else
  echo "RESULT: fail"
  echo "RUN TESTS END-MARKER"
  exit 1
fi
