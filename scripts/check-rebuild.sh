#!/usr/bin/env bash
# Check the native source distribution without using the parent checkout.
set -euo pipefail
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
(cd .lake/release && sha256sum -c SHA256SUMS)
tar xzf .lake/release/webmcp-id-linux-x86_64.tar.gz -C "$work"
(
  cd "$work"
  make release
  bash scripts/check-release.sh
)
echo 'PASS rebuilt and checked the native package from its extracted contents'
