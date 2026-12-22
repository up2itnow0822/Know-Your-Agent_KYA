#!/usr/bin/env bash
# Keep restored source and descendant temporary builds outside the checkout.
release_scratch() {
  local checkout base scratch
  checkout=$(cd -- "$1" && pwd -P) || return 1
  base=$(cd -- "${TMPDIR:-/tmp}" && pwd -P) || return 1
  case "$base/" in
    "$checkout/"*) base=$(cd -- /tmp && pwd -P) || return 1 ;;
  esac
  scratch=$(mktemp -d "$base/kya-release.XXXXXXXX") || return 1
  case "$scratch/" in
    "$checkout/"*)
      rmdir -- "$scratch"
      printf 'release-scratch: No temporary directory outside the checkout.\n' >&2
      return 1
      ;;
  esac
  if ! mkdir "$scratch/tmp"; then
    rmdir -- "$scratch"
    return 1
  fi
  printf '%s\n' "$scratch"
}
