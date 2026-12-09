#!/usr/bin/env bash
# Security scans, run the same way on your laptop and in GitHub Actions.
# Needs docker. Makes no cloud calls and changes nothing.
#   usage: scripts/security-scan.sh secrets          # secrets anywhere in git history
#          scripts/security-scan.sh deps             # known-vulnerable NuGet packages
#          scripts/security-scan.sh iac              # Terraform misconfigurations
#          scripts/security-scan.sh workflows        # mistakes in the GitHub Actions workflow files
#          scripts/security-scan.sh image <ref>      # OS + dependency CVEs in a container image
#          scripts/security-scan.sh all              # secrets, deps, iac and workflows
#
# Each scan exits non-zero when it finds something, which fails the pipeline job.
# Tool versions are pinned so a scanner update cannot change results by surprise.
set -euo pipefail
cd "$(dirname "$0")/.."

GITLEAKS_IMAGE="ghcr.io/gitleaks/gitleaks:v8.30.1"
TRIVY_IMAGE="aquasec/trivy:0.77.0"
ACTIONLINT_IMAGE="rhysd/actionlint:1.7.7"
DOTNET_SDK_IMAGE="mcr.microsoft.com/dotnet/sdk:10.0"

# Fail on serious problems only. --ignore-unfixed skips CVEs that have no patch yet,
# because the team cannot act on those.
SEVERITY="HIGH,CRITICAL"

scan_secrets() {
  echo ">> Secrets: scanning the full git history with gitleaks"
  docker run --rm -v "$PWD:/repo" "$GITLEAKS_IMAGE" detect --source /repo --redact --no-banner
}

scan_deps() {
  echo ">> Dependencies: checking NuGet packages (direct and transitive) for known vulnerabilities"
  rc=0
  out="$(docker run --rm -v "$PWD/app:/work" -w /work "$DOTNET_SDK_IMAGE" \
    sh -c 'set -e; for p in src/App.csproj tests/App.Tests.csproj; do dotnet list "$p" package --vulnerable --include-transitive; done' 2>&1)" || rc=$?
  echo "$out"
  # a scan that could not run is a failure, never a silent pass
  if [ "$rc" -ne 0 ]; then
    echo "FAIL: the dependency scan itself failed (exit $rc), see output above" >&2
    exit 1
  fi
  # dotnet list always exits 0, so look for its "found vulnerabilities" wording ourselves
  if echo "$out" | grep -q "has the following vulnerable packages"; then
    echo "FAIL: vulnerable NuGet packages found (see above)" >&2
    exit 1
  fi
  echo "OK: no known-vulnerable packages"
}

scan_iac() {
  echo ">> Infrastructure as code: scanning infra/ for Terraform misconfigurations"
  docker run --rm -v "$PWD/infra:/infra" "$TRIVY_IMAGE" config /infra \
    --severity "$SEVERITY" --exit-code 1
}

scan_workflows() {
  echo ">> Workflows: linting .github/workflows with actionlint"
  docker run --rm -v "$PWD:/repo" -w /repo "$ACTIONLINT_IMAGE" -color
  echo "OK: workflow files look correct"
}

scan_image() {
  ref="${1:?usage: $0 image <image-ref>}"
  echo ">> Container image: scanning $ref for $SEVERITY vulnerabilities"

  # Time-limited exceptions live in .trivyignore (each line has an expiry date)
  ignore=()
  if [ -f .trivyignore ]; then
    echo "   using exceptions from .trivyignore (they expire; see the file)"
    ignore=(-v "$PWD/.trivyignore:/.trivyignore:ro" --env TRIVY_IGNOREFILE=/.trivyignore)
  fi

  if docker image inspect "$ref" >/dev/null 2>&1; then
    # image only exists on this machine: let trivy read it from the local docker daemon
    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock ${ignore[@]+"${ignore[@]}"} "$TRIVY_IMAGE" image \
      --severity "$SEVERITY" --ignore-unfixed --exit-code 1 "$ref"
  else
    # image is in a registry (the pipeline scans the exact digest it is about to deploy)
    docker run --rm ${ignore[@]+"${ignore[@]}"} "$TRIVY_IMAGE" image \
      --severity "$SEVERITY" --ignore-unfixed --exit-code 1 "$ref"
  fi
}

case "${1:-all}" in
  secrets) scan_secrets ;;
  deps)    scan_deps ;;
  iac)     scan_iac ;;
  workflows) scan_workflows ;;
  image)   shift; scan_image "$@" ;;
  all)     scan_secrets; scan_deps; scan_iac; scan_workflows ;;
  *)       echo "usage: $0 {secrets|deps|iac|workflows|image <ref>|all}" >&2; exit 2 ;;
esac
