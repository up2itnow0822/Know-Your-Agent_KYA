#!/usr/bin/env bash
# Usage with build products or installed paths: check-cli.sh [NATIVE [NODE_CLI]]
set -euo pipefail
umask 077
bin=$(realpath "${1:-.lake/build/bin/agent-id}")
cli=$(realpath "${2:-dist/cli.js}")
work=$(realpath "$(mktemp -d)")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
export TMPDIR="$work/state"
mkdir "$TMPDIR"
mkfifo stdin
# Leave stdin open and empty. Any metadata, usage or explanation command that reads it will hang.
exec 3<>stdin

expect() {
  local expected=$1 code=0
  shift
  timeout 15 "$@" <&3 >stdout 2>stderr 3<&- || code=$?
  if [[ "$code" != "$expected" ]]; then
    printf 'Expected exit %s, got %s from %s\n' "$expected" "$code" "$*" >&2
    cat stderr >&2
    exit 1
  fi
  if [[ "$expected" == 0 ]]; then
    test ! -s stderr
  else
    test ! -s stdout
    test -s stderr
  fi
}

expect 0 "$bin" --help
grep -Fq 'Usage: agent-id COMMAND [ARGS]' stdout
expect 0 "$bin" --version
printf '2.5.0\n' | cmp -s - stdout
for command in doctor demo explain keygen public document init policy enroll status inspect issue delegate \
  challenge present preview review approve authorize references batch withdraw history reservations audit audit-from; do
  expect 0 "$bin" "$command" --help
  grep -Fq "Usage: agent-id $command" stdout
  grep -Fq 'Standard input:' stdout
done
expect 2 "$bin"
expect 2 "$bin" authorise "$work/ledger"
grep -Fq 'unknown command' stderr
expect 2 "$bin" issye "$work/key" did:web:agent.example
grep -Fq 'unknown command' stderr
expect 2 "$bin" init
grep -Fq 'Usage: agent-id init DB' stderr
expect 2 "$bin" keygen "$work/key"
expect 2 "$bin" authorize "$work/ledger" extra
expect 2 "$bin" references "$work/ledger"
expect 0 "$bin" references --help
grep -Fq 'No ledger access' stdout
test ! -e ledger
test ! -e key
test ! -e ./--help

for reason in invalid expired untrusted withdrawn wrong_context delegation policy operation approval \
  challenge exhausted unavailable; do
  expect 0 "$bin" explain "$reason"
  jq -e --arg reason "$reason" '
    keys == ["meaning", "nextStep", "reason"] and .reason == $reason and
    ([.meaning, .nextStep] | all(type == "string" and length > 0))
  ' stdout >/dev/null
done
expect 2 "$bin" explain allow
grep -Fq 'unknown denial reason' stderr
expect 0 "$bin" explain invalid
jq -e '.meaning | contains("operation")' stdout >/dev/null

# Metadata is available even when an installation is incomplete.
cp "$cli" standalone.cjs
expect 0 node standalone.cjs --help
grep -Fq 'Usage: webmcp-id doctor | demo' stdout
expect 0 node standalone.cjs --version
printf '2.5.0\n' | cmp -s - stdout
expect 2 node standalone.cjs doctor
grep -Fq 'Cannot load the client' stderr

export CLI_CHECK_TRIPWIRE="$work/native-launch"
export CLI_CHECK_SENTINEL='private-cli-fixture'
export WEBMCP_AGENT_ID="$work/failing-gate"
cat > "$WEBMCP_AGENT_ID" <<'SH'
#!/bin/sh
: > "$CLI_CHECK_TRIPWIRE"
printf '%s\n' "$CLI_CHECK_SENTINEL"
printf '%s\n' "$CLI_CHECK_SENTINEL" >&2
exit 42
SH
chmod +x "$WEBMCP_AGENT_ID"
expect 0 node "$cli" --help
grep -Fq 'Usage: webmcp-id doctor | demo' stdout
expect 0 node "$cli" --version
printf '2.5.0\n' | cmp -s - stdout
for command in doctor demo; do
  expect 0 node "$cli" "$command" --help
  grep -Fq "Usage: webmcp-id $command" stdout
  grep -Fq 'WEBMCP_AGENT_ID' stdout
  expect 2 node "$cli" "$command" extra
  grep -Fq "Usage: webmcp-id $command" stderr
done
expect 2 node "$cli"
expect 2 node "$cli" doctro
grep -Fq 'unknown command' stderr
test ! -e "$CLI_CHECK_TRIPWIRE"
test -z "$(find "$TMPDIR" -mindepth 1 -print -quit)"

check_diagnostic() {
  grep -Fq "$1" stderr
  if grep -Fq "$CLI_CHECK_SENTINEL" stderr; then
    printf 'Diagnostic exposed a private fixture value\n' >&2
    return 1
  fi
}

if [[ -e "$(dirname "$cli")/../.lake/build/bin/agent-id" ]]; then
  expect 0 env -u WEBMCP_AGENT_ID node "$cli" doctor
else
  expect 2 env -u WEBMCP_AGENT_ID node "$cli" doctor
  check_diagnostic 'Native gate is not configured'
fi
expect 2 env WEBMCP_AGENT_ID="$CLI_CHECK_SENTINEL" node "$cli" doctor
check_diagnostic 'absolute path'
expect 2 env WEBMCP_AGENT_ID="$work/$CLI_CHECK_SENTINEL" node "$cli" doctor
check_diagnostic 'program was not found'
touch "$work/non-executable"
expect 2 env WEBMCP_AGENT_ID="$work/non-executable" node "$cli" doctor
check_diagnostic 'Could not execute the native gate'
expect 2 node "$cli" doctor
check_diagnostic 'Native gate command failed'
test -e "$CLI_CHECK_TRIPWIRE"
cat > "$work/bad-response" <<'SH'
#!/bin/sh
printf '%s\n' "$CLI_CHECK_SENTINEL" >&2
printf '{"status":"ready","lean":"4.37.0","profile":"%s"}\n' "$CLI_CHECK_SENTINEL"
SH
chmod +x "$work/bad-response"
expect 2 env WEBMCP_AGENT_ID="$work/bad-response" node "$cli" doctor
check_diagnostic 'invalid response'

expect 0 "$bin" doctor
jq -e '.status == "ready" and .profile == "webmcp-id/2"' stdout >/dev/null
cp stdout native-doctor.json
expect 0 env WEBMCP_AGENT_ID="$bin" node "$cli" doctor
jq -e --slurpfile native native-doctor.json '
  (.node | type == "string" and length > 0) and del(.node) == $native[0]
' stdout >/dev/null
expect 0 env WEBMCP_AGENT_ID="$bin" node "$cli" demo
jq -e '.http == [200, 403, 403] and .decisions == ["allow", "challenge", "withdrawn"] and .audit == "verified"' \
  stdout >/dev/null

# An option-like ledger name is still a positional filename.
"$bin" init --version >stdout <<'JSON'
{"tenant":"ops","audience":"https://files.example","authority":"did:web:issuer.example",
"version":"r1","rules":[{"action":"read","resource":"file:7","method":"GET"}]}
JSON
jq -e '.status == "ok"' stdout >/dev/null
test -f ./--version
echo 'PASS CLI help, versions, denial explanations, doctor diagnostics and profile compatibility'
