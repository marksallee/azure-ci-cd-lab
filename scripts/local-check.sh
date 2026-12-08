#!/usr/bin/env bash
# Zero-cost checks you can run before anything touches Azure or GitHub.
# Needs: docker (or a local .NET 10 SDK for the unit tests). Makes no cloud calls and pushes nothing.
#   usage: scripts/local-check.sh
set -euo pipefail
cd "$(dirname "$0")/.."

have_docker=""
if command -v docker >/dev/null && docker info >/dev/null 2>&1; then have_docker=yes; fi

echo ">> 1/3 .NET unit tests"
if command -v dotnet >/dev/null; then
  dotnet test app/tests/App.Tests.csproj
elif [ -n "$have_docker" ]; then
  # no local SDK: run the tests inside the official SDK image instead
  docker run --rm -v "$PWD/app:/work" -w /work/tests mcr.microsoft.com/dotnet/sdk:10.0 dotnet test
else
  echo "Need either the .NET 10 SDK or docker to run the tests" >&2; exit 1
fi

if [ -z "$have_docker" ]; then
  echo ">> docker not available: skipping image build and run"
  exit 0
fi

echo ">> 2/3 Build the image locally (not pushed anywhere)"
docker build -t azure-ci-cd-lab:local .

echo ">> 3/3 Run it and run the same smoke + integration tests the pipeline uses"
cid="$(docker run -d --rm -p 8082:8080 -e APP_ENV=local -e APP_PLATFORM=laptop -e APP_VERSION=localtest azure-ci-cd-lab:local)"
trap 'docker stop "$cid" >/dev/null' EXIT
scripts/smoke-test.sh http://localhost:8082 localtest local --full
echo "OK: the image works; the pipeline would promote exactly this build."
