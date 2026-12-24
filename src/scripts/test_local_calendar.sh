#!/bin/bash
# Run live EventKit tests only in a new simulator, never on an existing account.
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
    18.1) model=iPhone-16-Pro ;;
    27.2) model=iPhone-18-Pro-Max ;;
    *) echo "Usage: $0 18.1|27.2" >&2; exit 2 ;;
esac

runtime="com.apple.CoreSimulator.SimRuntime.iOS-${1/./-}"
results=$(mktemp -d "${TMPDIR:-/tmp}/WeekspanTests.XXXXXX")
device=""
cleanup() {
    local status=$?
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" || status=1
    fi
    if [[ $status == 0 && ${WEEKSPAN_KEEP_RESULTS:-0} != 1 ]]; then
        rm -rf -- "$results"
    else
        echo "Local test results: $results"
    fi
    exit "$status"
}
trap cleanup EXIT
device=$(xcrun simctl create Weekspan-Disposable "com.apple.CoreSimulator.SimDeviceType.$model" "$runtime")
xcrun simctl bootstatus "$device" -b
data="${WEEKSPAN_TEST_DATA:-$results/DerivedData}"
args=(-project src/Weekspan.xcodeproj -scheme Weekspan -destination "platform=iOS Simulator,id=$device"
      -derivedDataPath "$data" -parallel-testing-enabled NO -only-testing:WeekspanTests)
xcodebuild build-for-testing "${args[@]}" -quiet
xcrun simctl install "$device" "$data/Build/Products/Debug-iphonesimulator/Weekspan.app"
xcrun simctl privacy "$device" grant calendar org.limeime.weekspan
xcodebuild test-without-building "${args[@]}" -resultBundlePath "$results/tests.xcresult" -quiet
xcrun xcresulttool get test-results summary --path "$results/tests.xcresult" > "$results/summary.json"
xcrun xcresulttool get test-results tests --path "$results/tests.xcresult" > "$results/tests.json"
python3 - "$results" <<'PY'
from pathlib import Path
import json, sys
root = Path(sys.argv[1])
summary = json.loads((root / "summary.json").read_text())
for key in ("passedTests", "failedTests", "skippedTests", "expectedFailures"):
    print(key, summary[key])
if summary["skippedTests"] or summary["failedTests"]:
    sys.exit("Incomplete run. Check the simulator grant and test failures.")
def leaves(node):
    if node.get("nodeType") == "Test Case":
        yield node
    for child in node.get("children", []):
        yield from leaves(child)
tests = json.loads((root / "tests.json").read_text())
ran = {case["name"].split("(")[0] for group in tests["testNodes"] for case in leaves(group)
       if "LocalCalendarTests" in case.get("nodeIdentifier", "")}
required = {"testNativeCreation", "testMovePreservesIndependentEdit", "testCalendarColorRoundTrip",
            "testDetachedSeriesScopes", "testInboxOpensTheSelectedOccurrence", "testWeeklyNotesAfterMovingOccurrence", "testLocalSeriesRoundTrip"}
if required - ran:
    sys.exit("Missing EventKit tests: " + ", ".join(sorted(required - ran)))
PY
