#!/bin/bash
set -euo pipefail

if [[ $# != 2 ]]
then
    echo "Usage: $0 <baseline-commit> <dedicated-simulator-udid>" >&2
    exit 2
fi

script_directory=$(cd "$(dirname "$0")" && pwd)
repository=$(git -C "$script_directory" rev-parse --show-toplevel)
baseline=$(git -C "$repository" rev-parse --verify "$1^{commit}")
simulator=$2
scratch=$(mktemp -d /tmp/rat-day-identity.XXXXXX)

finish_probe() {
    local status=$?
    if [[ $status == 0 ]]
    then
        /bin/rm -rf -- "$scratch"
    else
        echo "Verification failed. Logs and scratch files are in $scratch" >&2
    fi
}

trap finish_probe EXIT

mkdir -p "$scratch/baseline" "$scratch/candidate"
git -C "$repository" archive "$baseline" | tar -x -C "$scratch/baseline"
cp -R \
    "$repository/Rat" "$repository/RatTests" "$repository/RatUITests" "$repository/Rat.xcodeproj" "$scratch/candidate/"

conditions=DEBUG
if grep -q 'var dayTemplateID:' "$scratch/baseline/Rat/BusinessLogic/Domain/WorkoutSession.swift"
then
    conditions+=" BASELINE_HAS_DAY_TEMPLATE_ID"
fi

store_name="RatDayIdentity-$(uuidgen)"
for phase in baseline candidate
do
    sed "s/__STORE_NAME__/$store_name/g" "$script_directory/DayIdentityMigrationProbeTests.swift" \
        > "$scratch/$phase/RatTests/Tests/DayIdentityMigrationProbeTests.swift"
done

for phase in baseline candidate
do
    echo "Running $phase probes on the dedicated simulator ($conditions)"

    test_arguments=(
        -project "$scratch/$phase/Rat.xcodeproj" -scheme Rat
        -destination "platform=iOS Simulator,id=$simulator"
        -derivedDataPath "$scratch/$phase-build" -parallel-testing-enabled NO
        -resultBundlePath "$scratch/$phase.xcresult" -collect-test-diagnostics never
        test -only-testing:RatTests/DayIdentityMigrationProbeTests
    )
    phase_conditions=$conditions
    if [[ $phase == baseline ]]
    then
        phase_conditions+=" DAY_IDENTITY_BASELINE"
    fi
    test_arguments+=("SWIFT_ACTIVE_COMPILATION_CONDITIONS=$phase_conditions")
    expected_tests=9

    xcodebuild "${test_arguments[@]}" > "$scratch/$phase-test.log" 2>&1
    xcrun xcresulttool get test-results summary --path "$scratch/$phase.xcresult" --format json \
        | python3 -c '
import json
import sys

result = json.load(sys.stdin)
assert result["passedTests"] == int(sys.argv[1])
assert result["failedTests"] == 0
' "$expected_tests"
done

echo \
    "Day identity and reminder migration passed. The isolated simulator retains probe stores prefixed with $store_name."
