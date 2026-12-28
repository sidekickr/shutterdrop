#!/usr/bin/env bash
#
# The test gate. There is no CI, so this is what has to pass before work is done.
#
#   ./scripts/baseline.sh            run the tests and write the summary
#   ./scripts/baseline.sh --check    run, then compare the summary with the committed one
#
# The summary, docs/baselines/test_baseline.txt, is committed: one sorted line per test with
# its result. Its `#` lines say what it ran on and are not compared.
#
# It runs on a simulator of its own, "Shutterdrop iPhone", made on the newest installed iOS
# when it is missing, so it never meets another project's tests on a shared one.
#
# Exit status: 1 when --check finds a difference, otherwise xcodebuild's own.

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE="Shutterdrop iPhone"
DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
OUT_DIR="$PROJECT_DIR/build"
BUNDLE="$OUT_DIR/baseline.xcresult"
LOG="$OUT_DIR/baseline.log"
SUMMARY="$PROJECT_DIR/docs/baselines/test_baseline.txt"

CHECK=0
case "${1:-}" in
  "")       ;;
  --check)  CHECK=1 ;;
  *)        echo "usage: ${0##*/} [--check]" >&2; exit 2 ;;
esac

mkdir -p "$OUT_DIR" "$(dirname "$SUMMARY")"

UDID="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
found = [(runtime, d["udid"]) for runtime, devices in json.load(sys.stdin)["devices"].items()
         for d in devices if d["name"] == sys.argv[1]]
print(max(found)[1] if found else "")' "$DEVICE")"
if [[ -z "$UDID" ]]; then
  UDID="$(xcrun simctl create "$DEVICE" "$DEVICE_TYPE")"
  echo "made the simulator \"$DEVICE\""
fi

rm -rf "$BUNDLE"
set +e
xcodebuild test -project "$PROJECT_DIR/Shutterdrop.xcodeproj" -scheme Shutterdrop \
  -destination "id=$UDID" -derivedDataPath "$OUT_DIR/DerivedDataTests" \
  -resultBundlePath "$BUNDLE" -quiet > "$LOG" 2>&1
STATUS=$?
set -e
grep -E 'error:' "$LOG" | sort -u | head -40 || true

# A run that built nothing or crashed still leaves a bundle. It must not become the baseline.
if ! python3 - "$BUNDLE" "$DEVICE" > "$SUMMARY.tmp" <<'PY'
import json, subprocess, sys

bundle, device = sys.argv[1:]

def results(what):
    return json.loads(subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", what, "--path", bundle],
        check=True, capture_output=True, text=True).stdout)

rows = []
def walk(nodes, trail):
    for node in nodes or []:
        name = node.get("name", "")
        if node.get("nodeType") == "Test Case":
            result = node.get("result", "unknown").lower().replace(" ", "_")
            rows.append((" / ".join(trail + [name]), result))
        else:
            walk(node.get("children"), trail + [name])

walk(results("tests").get("testNodes"), [])
if not rows or any("System Failures" in name for name, _ in rows):
    sys.exit("error: the run has no test results")
on = results("summary")["devicesAndConfigurations"][0]["device"]
xcode = subprocess.run(["xcodebuild", "-version"], check=True, capture_output=True, text=True)
print("# Written by scripts/baseline.sh")
print(f"# {device}, iOS {on['osVersion']} ({on.get('osBuildNumber', '?')}), "
      + " ".join(xcode.stdout.split("\n")[0:2]))
print()
for name, result in sorted(rows):
    print(f"{result:<8} {name}")
print()
print(f"TOTAL {len(rows)} tests, {sum(r != 'passed' for _, r in rows)} not passed")
PY
then
  rm -f "$SUMMARY.tmp"
  echo "error: no summary written; see $LOG" >&2
  exit 1
fi
mv "$SUMMARY.tmp" "$SUMMARY"
grep -vE '^(#|passed|$)' "$SUMMARY"

# Only for the files this run compiled, so not part of the summary.
WARNINGS="$(grep -hE '^[^:]+:[0-9]+:[0-9]+: warning: ' "$LOG" | sort -u || true)"
echo "WARNINGS $(grep -c . <<<"$WARNINGS" || true)"
[[ -z "$WARNINGS" ]] || echo "$WARNINGS"

if [[ "$CHECK" == 1 ]]; then
  body() { grep -vE '^(#|$)' || true; }
  if diff -u <(git -C "$PROJECT_DIR" show HEAD:docs/baselines/test_baseline.txt | body) \
             <(body < "$SUMMARY"); then
    echo "same as the committed baseline"
  else
    exit 1
  fi
fi
exit "$STATUS"
