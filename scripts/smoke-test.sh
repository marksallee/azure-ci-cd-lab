#!/usr/bin/env bash
# Checks a running deployment. Used by the pipeline after each deploy, and by
# scripts/local-check.sh against a local container.
#   usage: scripts/smoke-test.sh <base-url> <expected-version> <expected-environment> [--full]
#
# Always: the app is healthy, and /version reports exactly the commit and the
#         environment we just deployed (so we know WHICH build is running where).
# --full: extra integration checks (unknown path returns 404, root matches /version).
set -euo pipefail

URL="${1:?usage: $0 <base-url> <expected-version> <expected-environment> [--full]}"
VERSION="${2:?expected version required}"
ENVIRONMENT="${3:?expected environment required}"
FULL="${4:-}"

fail() { echo "FAIL: $*" >&2; exit 1; }

# Scale-to-zero apps need a moment to start, so wait up to ~5 minutes.
echo "Waiting for $URL/healthz"
ok=""
for i in $(seq 1 30); do
  if curl -fs "$URL/healthz" >/dev/null 2>&1; then ok=yes; break; fi
  echo "  not ready yet ($i/30)"; sleep 10
done
[ -n "$ok" ] || fail "$URL/healthz never became healthy"

body="$(curl -fsS "$URL/version")"
echo "version endpoint: $body"
echo "$body" | grep -Eq "\"version\"[[:space:]]*:[[:space:]]*\"$VERSION\"" || fail "wrong version running (expected $VERSION)"
echo "$body" | grep -Eq "\"environment\"[[:space:]]*:[[:space:]]*\"$ENVIRONMENT\"" || fail "wrong environment (expected $ENVIRONMENT)"
echo "OK: healthy, version and environment match"

if [ "$FULL" = "--full" ]; then
  echo "Integration checks"
  code="$(curl -s -o /dev/null -w '%{http_code}' "$URL/does-not-exist")"
  [ "$code" = "404" ] || fail "unknown path returned $code, expected 404"
  root="$(curl -fsS "$URL/")"
  [ "$root" = "$body" ] || fail "/ and /version disagree"
  echo "OK: integration checks passed"
fi
