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

store_name="RatDayIdentity-$(uuidgen)"
for phase in baseline candidate
do
    sed "s/__STORE_NAME__/$store_name/g" "$script_directory/DayIdentityMigrationProbeTests.swift" \
        > "$scratch/$phase/RatTests/Tests/DayIdentityMigrationProbeTests.swift"
done

for phase in baseline candidate
do
    echo "Running $phase probes on the dedicated simulator"

    test_arguments=(
        -project "$scratch/$phase/Rat.xcodeproj" -scheme Rat
        -destination "platform=iOS Simulator,id=$simulator"
        -derivedDataPath "$scratch/$phase-build" -parallel-testing-enabled NO
        -resultBundlePath "$scratch/$phase.xcresult" -collect-test-diagnostics never
        test -only-testing:RatTests/DayIdentityMigrationProbeTests
    )
    if [[ $phase == baseline ]]
    then
        test_arguments+=("SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG DAY_IDENTITY_BASELINE")
    fi
    expected_tests=8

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

echo "Day identity migration passed. The isolated simulator retains probe stores prefixed with $store_name."
