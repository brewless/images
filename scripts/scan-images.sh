#!/usr/bin/env bash
# Scans the published images with Trivy for CRITICAL and HIGH vulnerabilities and prints one JSON
# document: [{"image": "brewless-base:php8.4", "findings": [{"id", "severity", "package", "installed",
# "fixed", "type"}]}]. `fixed` is null when no fix is out yet; `type` is what Trivy found it in
# (debian, alpine, composer, gobinary, ...). Used by .github/workflows/runtime-updates.yml.
# An image Trivy could not scan ends the script with exit code 1 and no document.
#
# Without IMAGES it scans the PHP images and the realtime image. With IMAGES, a list of names such as
# "brewless-base:rust brewless-builder:rust1.100", it scans those and nothing else: the watch of the
# Rust images (BL-412) is a job of its own and never changes what the PHP job sees.
set -euo pipefail

OWNER="${OWNER:-brewless}"
# The versions are the lines of php-versions, unless VERSIONS names them.
VERSIONS="${VERSIONS:-$(grep -E '^[0-9]+\.[0-9]+$' php-versions | tr '\n' ' ')}"
# Pinned, by digest: a scanner that changes under us changes what we rebuild for, and a tag can be moved.
TRIVY_IMAGE="${TRIVY_IMAGE:-aquasec/trivy:0.58.1@sha256:ab70a02200597efa04748f210f793936eb647cbcdb0ea69cc30b226d6f5a22c7}"

images=()
if [ -n "${IMAGES:-}" ]; then
  read -r -a images <<< "$IMAGES"
else
  for v in $VERSIONS; do images+=("brewless-base:php$v" "brewless-builder:php$v"); done
  images+=("brewless-realtime:$(tr -d '[:space:]' < realtime/VERSION)")
fi

errors=$(mktemp)
trap 'rm -f "$errors"' EXIT

echo '['
first=true
for image in "${images[@]}"; do
  # A scan that failed is not a clean image (BL-418): it is tried three times, and then the script
  # ends without a document, so nothing is reported and what Brewless knew of the image stays.
  report=''
  for attempt in 1 2 3; do
    if report=$(docker run --rm -v trivy-cache:/root/.cache "$TRIVY_IMAGE" image --quiet --scanners vuln \
        --severity CRITICAL,HIGH --format json "ghcr.io/$OWNER/$image" 2>"$errors") \
        && echo "$report" | jq -e 'type == "object" and has("SchemaVersion")' > /dev/null 2>&1; then
      break
    fi
    report=''
    [ "$attempt" = 3 ] || sleep "$((attempt * ${RETRY_SECONDS:-15}))"
  done
  if [ -z "$report" ]; then
    echo "::error::Trivy could not scan $image: $(tail -n 3 "$errors" | tr '\n' ' ')" >&2
    exit 1
  fi
  findings=$(echo "$report" | jq -c '[.Results[]? as $r | $r.Vulnerabilities[]? | {
      id: .VulnerabilityID, severity: .Severity, package: .PkgName,
      installed: .InstalledVersion, fixed: (if (.FixedVersion // "") == "" then null else .FixedVersion end),
      type: $r.Type }] | unique_by(.id + "|" + .package)')
  $first || echo ','
  first=false
  jq -cn --arg image "$image" --argjson findings "$findings" '{image: $image, findings: $findings}'
done
echo ']'
