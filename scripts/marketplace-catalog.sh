#!/usr/bin/env bash
# Offline Marketplace catalog tooling. See docs/marketplace/protocol.md.
#
#   validate <catalog> [previous-index.json]
#   build <catalog> <output-index.json> [previous-index.json]
#   describe <release-dir> [catalog]        print computed manifest fields
#   seal <release-dir>                      write the computed artifact block
#   check-reference                         rebuild the reference catalog and
#                                           compare with its committed index
#   update-reference                        rewrite the reference index
#
# Set RUNNING_OVERLAY_BIN to use a prebuilt binary instead of `swift build`.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
reference="$root/docs/marketplace/reference-catalog"
app="${RUNNING_OVERLAY_BIN:-}"

ensure_app() {
  if [[ -z "$app" ]]; then
    swift build --package-path "$root" >/dev/null
    app="$(swift build --package-path "$root" --show-bin-path)/RunningOverlay"
  fi
}

usage() {
  sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

[[ $# -ge 1 ]] || usage
command="$1"
shift
ensure_app

case "$command" in
  validate)
    [[ $# -ge 1 ]] || usage
    "$app" --marketplace-validate "$1" ${2:+--marketplace-previous "$2"}
    ;;
  build)
    [[ $# -ge 2 ]] || usage
    "$app" --marketplace-build "$1" --marketplace-output "$2" ${3:+--marketplace-previous "$3"}
    ;;
  describe)
    [[ $# -ge 1 ]] || usage
    "$app" --marketplace-describe "$1" ${2:+--marketplace-catalog "$2"}
    ;;
  seal)
    [[ $# -eq 1 ]] || usage
    described="$("$app" --marketplace-describe "$1")"
    python3 - "$1/manifest.json" "$described" <<'PY'
import json
import sys

path, described = sys.argv[1], json.loads(sys.argv[2])
with open(path, encoding="utf-8") as handle:
    manifest = json.load(handle)
manifest["artifact"] = described["artifact"]
with open(path, "w", encoding="utf-8") as handle:
    json.dump(manifest, handle, indent=2, ensure_ascii=False)
    handle.write("\n")
print(f"sealed {path}: {described['artifact']['sha256']}")
PY
    ;;
  check-reference)
    temporary="$(mktemp -d)"
    trap 'rm -rf "$temporary"' EXIT
    "$app" --marketplace-build "$reference" --marketplace-output "$temporary/index.json" >/dev/null
    if ! cmp -s "$temporary/index.json" "$reference/catalog/index.json"; then
      diff -u "$reference/catalog/index.json" "$temporary/index.json" || true
      echo "Reference catalog index is stale; run ./scripts/marketplace-catalog.sh update-reference" >&2
      exit 1
    fi
    echo "Reference catalog index is current."
    ;;
  update-reference)
    "$app" --marketplace-build "$reference" --marketplace-output "$reference/catalog/index.json"
    ;;
  *)
    usage
    ;;
esac
