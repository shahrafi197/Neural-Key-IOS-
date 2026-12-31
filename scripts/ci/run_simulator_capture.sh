#!/usr/bin/env bash
# Builds the app, boots an iPhone Pro Max simulator (newest available model first), runs the
# screen-capture UI tests and collects screenshots, logs and the .xcresult bundle into
# $OUTPUT_DIR.
#   CAPTURE_TESTS  comma-separated -only-testing identifiers; empty runs every UI test.
#   EXTRA_DEVICES  comma-separated simulators that rerun the same tests (screenshots/<device>/).
#   STRIP_FRAMEWORKS=1  tests the app with the smaller frameworks of an archive.
#   SLOW_MAC=1     waits until the Mac is quiet after the build, and gives a failed test a second try.
#   SIM_RUNTIME    iOS version to test on (e.g. 17); PREFERRED_DEVICES picks the model.
set -euo pipefail

# The tests and keyboards to use (scripts/ci/capture-config.sh), unless set already.
source "$(dirname "$0")/capture-config.sh"

PROJECT="${PROJECT:-NeuralKey.xcodeproj}"
SCHEME="${SCHEME:-NeuralKey}"
OUTPUT_DIR="${OUTPUT_DIR:-$PWD/simulator-captures}"
DERIVED_DATA="${DERIVED_DATA:-$PWD/.build/DerivedData}"
PREFERRED_DEVICES="${PREFERRED_DEVICES:-iPhone 18 Pro Max,iPhone 17 Pro Max,iPhone 16 Pro Max}"
EXTRA_DEVICES="${EXTRA_DEVICES:-}"
CAPTURE_TESTS="${CAPTURE_TESTS:-}"

ONLY_TESTING_ARGS=()
if [[ -n "$CAPTURE_TESTS" ]]; then
  IFS=',' read -r -a CAPTURE_TEST_LIST <<< "$CAPTURE_TESTS"
  for capture_test in "${CAPTURE_TEST_LIST[@]}"; do
    ONLY_TESTING_ARGS+=("-only-testing:$capture_test")
  done
fi

mkdir -p "$OUTPUT_DIR/screenshots" "$OUTPUT_DIR/logs"
rm -rf "$OUTPUT_DIR/TestResults.xcresult"

# SIM_RUNTIME (e.g. 17 or 18.6): test on that iOS version instead of the newest. It is
# downloaded first when the machine doesn't have it (17 -> 17.5, 18 -> 18.6 unless exact).
SIM_RUNTIME="${SIM_RUNTIME:-}"
if [[ -n "$SIM_RUNTIME" ]]; then
  has_runtime() {
    xcrun simctl list runtimes --json | python3 -c '
import json, sys
want = sys.argv[1]
ok = any(r.get("isAvailable") and r.get("name", "").startswith("iOS") and
         (r["version"] == want or r["version"].startswith(want + "."))
         for r in json.load(sys.stdin)["runtimes"])
sys.exit(0 if ok else 1)
' "$SIM_RUNTIME"
  }
  if ! has_runtime; then
    case "$SIM_RUNTIME" in
      17) download_version=17.5 ;;
      18) download_version=18.6 ;;
      26) download_version=26.2 ;;
      *) download_version="$SIM_RUNTIME" ;;
    esac
    echo "Downloading the iOS $download_version simulator runtime..."
    xcodebuild -downloadPlatform iOS -buildVersion "$download_version" 2>&1 | tail -5 || true
  fi
  xcrun simctl list runtimes | grep iOS || true
fi


read -r RUNTIME_ID DEVICE_TYPE_ID DEVICE_NAME RUNTIME_NAME < <(
  xcrun simctl list runtimes --json | python3 -c '
import json, sys
preferred = [name.strip() for name in sys.argv[1].split(",")]
want = sys.argv[2]
runtimes = [
    r for r in json.load(sys.stdin)["runtimes"]
    if r.get("isAvailable") and (r.get("platform") == "iOS" or r.get("name", "").startswith("iOS"))
    and (not want or r["version"] == want or r["version"].startswith(want + "."))
]
runtimes.sort(key=lambda r: [int(p) for p in r["version"].split(".")], reverse=True)
for runtime in runtimes:
    supported = {t["name"]: t["identifier"] for t in runtime.get("supportedDeviceTypes", [])}
    for name in preferred:
        if name in supported:
            print(runtime["identifier"], supported[name], name.replace(" ", "_"), runtime["name"].replace(" ", "_"))
            sys.exit(0)
sys.exit("No iOS runtime supports any of: " + ", ".join(preferred))
' "$PREFERRED_DEVICES" "$SIM_RUNTIME"
)
DEVICE_NAME="${DEVICE_NAME//_/ }"
RUNTIME_NAME="${RUNTIME_NAME//_/ }"

UDID="$(xcrun simctl create "NeuralKey Capture" "$DEVICE_TYPE_ID" "$RUNTIME_ID")"
echo "$DEVICE_NAME ($RUNTIME_NAME)" > "$OUTPUT_DIR/logs/device.txt"
echo "Simulator: $DEVICE_NAME, $RUNTIME_NAME, $UDID"

prepare_simulator() {
  local udid="$1"
  # Show the on-screen keyboard so system keyboards (NeuralKey) can be tested.
  defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false || true
  # SIM_KEYBOARDS (comma-separated iOS keyboard IDs): the phone's keyboards, set before it boots,
  # so the native keyboard of each app language can be compared with Neural Key's.
  if [[ -n "${SIM_KEYBOARDS:-}" ]]; then
    local prefs="$HOME/Library/Developer/CoreSimulator/Devices/$udid/data/Library/Preferences"
    mkdir -p "$prefs"
    local keyboards=()
    IFS=',' read -r -a keyboards <<< "$SIM_KEYBOARDS"
    defaults write "$prefs/.GlobalPreferences" AppleKeyboards -array "${keyboards[@]}"
    defaults write "$prefs/.GlobalPreferences" AppleKeyboardsExpanded -int 1
    echo "Keyboards: ${keyboards[*]}"
  fi
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b
  if [[ -n "${SIM_KEYBOARDS:-}" ]]; then
    # iOS rewrites its keyboard list on first boot, so set it again in the running phone.
    local active=()
    IFS=',' read -r -a active <<< "$SIM_KEYBOARDS"
    xcrun simctl spawn "$udid" defaults write -g AppleKeyboards -array "${active[@]}" || true
    xcrun simctl spawn "$udid" defaults write -g AppleKeyboardsExpanded -int 1 || true
    xcrun simctl spawn "$udid" defaults read -g AppleKeyboards || true
  fi
  xcrun simctl ui "$udid" appearance light
  xcrun simctl status_bar "$udid" override \
    --time "9:41" \
    --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 \
    --batteryState charged --batteryLevel 100
}

device_type_for() {
  xcrun simctl list runtimes --json | python3 -c '
import json, sys
runtime_id, name = sys.argv[1], sys.argv[2]
for runtime in json.load(sys.stdin)["runtimes"]:
    if runtime["identifier"] == runtime_id:
        for device_type in runtime.get("supportedDeviceTypes", []):
            if device_type["name"] == name:
                print(device_type["identifier"])
                sys.exit(0)
' "$RUNTIME_ID" "$1"
}

LOG_PID=""
PERMISSIONS_LOG_PID=""
EXTRA_UDID=""
cleanup() {
  if [[ -n "$LOG_PID" ]]; then
    kill "$LOG_PID" "$PERMISSIONS_LOG_PID" 2>/dev/null || true
  fi
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
  xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
  if [[ -n "$EXTRA_UDID" ]]; then
    xcrun simctl shutdown "$EXTRA_UDID" >/dev/null 2>&1 || true
    xcrun simctl delete "$EXTRA_UDID" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

prepare_simulator "$UDID"

build_for_testing() {
  xcodebuild build-for-testing \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Debug \
    -destination "id=$UDID" \
    -derivedDataPath "$DERIVED_DATA" \
    GEMINI_API_KEY="${GEMINI_API_KEY:-}" \
    ${META_CLIENT_TOKEN:+META_CLIENT_TOKEN="$META_CLIENT_TOKEN"} \
    "$@" \
    2>&1 | tee -a "$OUTPUT_DIR/logs/build-for-testing.log"
}

# "Sign to Run Locally" (no team or certificate): Xcode then gives the simulator build its
# entitlements the way it does on a Mac, so the App Group and the keychain (which Firebase needs
# for Remote Config) work. If that fails, build unsigned and sign ad hoc below.
SIGNED_BY_XCODE=1
if ! build_for_testing CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=- \
    CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER=; then
  echo "Signed simulator build failed; building unsigned instead"
  SIGNED_BY_XCODE=0
  build_for_testing CODE_SIGNING_ALLOWED=NO
fi

# The simulator only registers app extensions that carry a signature, so the
# unsigned CI build is signed ad hoc (no team or certificate needed).
APP_PRODUCT="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/NeuralKey.app"
if [[ "$SIGNED_BY_XCODE" == 0 && -d "$APP_PRODUCT/PlugIns" ]]; then
  for appex in "$APP_PRODUCT"/PlugIns/*.appex; do
    codesign --force --deep --sign - --timestamp=none "$appex"
  done
  codesign --force --sign - --timestamp=none "$APP_PRODUCT"
  codesign --verify --deep "$APP_PRODUCT" && echo "Ad hoc signed $APP_PRODUCT"
fi

if [[ "${STRIP_FRAMEWORKS:-}" == 1 ]]; then
  bash "$(dirname "$0")/../strip_frameworks.sh" "$APP_PRODUCT/Frameworks" -
  codesign --force --sign - --timestamp=none --preserve-metadata=identifier,entitlements,flags "$APP_PRODUCT"
  codesign --verify --deep "$APP_PRODUCT"
fi

xcrun simctl spawn "$UDID" log stream --level default --style compact \
  --predicate 'process == "NeuralKey" OR process BEGINSWITH "NeuralKeyKeyboard"' > "$OUTPUT_DIR/logs/app.log" 2>&1 &
LOG_PID=$!
# What iOS does with the app's permission requests (tccd decides, SpringBoard shows the question).
xcrun simctl spawn "$UDID" log stream --level info --style compact \
  --predicate 'process == "tccd" OR (process == "SpringBoard" AND (eventMessage CONTAINS[c] "alert" OR eventMessage CONTAINS[c] "tcc" OR eventMessage CONTAINS[c] "tracking"))' \
  > "$OUTPUT_DIR/logs/permissions.log" 2>&1 &
PERMISSIONS_LOG_PID=$!


# Host capture helper: UI tests drop request files here to have the simulator
# screenshotted while a key is held down (XCTest cannot screenshot mid-touch), or filmed.
# See hostCapture(_:command:) in the UI tests.
REQUEST_DIR="$OUTPUT_DIR/screenshots/.requests"
mkdir -p "$REQUEST_DIR"
capture_agent() {
  local request name command film_pid=""
  while true; do
    for request in "$REQUEST_DIR"/*.request; do
      [[ -e "$request" ]] || continue
      name="$(basename "$request" .request)"
      command="$(cat "$request")"
      case "$command" in
        screenshot)
          echo "$(date +%T) request $name"
          sleep 1.2
          xcrun simctl io "$UDID" screenshot --type=png "$OUTPUT_DIR/screenshots/$name.png" >/dev/null 2>&1 \
            || echo "Host screenshot $name failed"
          echo "$(date +%T) captured $name"
          ;;
        film)
          xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUTPUT_DIR/screenshots/$name.mp4" >/dev/null 2>&1 &
          film_pid=$!
          sleep 2
          echo "$(date +%T) filming $name"
          ;;
        film-end)
          # simctl writes the end of the film once it is interrupted.
          kill -INT "$film_pid" 2>/dev/null || true
          for _ in $(seq 1 20); do
            kill -0 "$film_pid" 2>/dev/null || break
            sleep 0.5
          done
          echo "$(date +%T) filmed $name"
          ;;
        appearance-dark|appearance-light)
          xcrun simctl ui "$UDID" appearance "${command#appearance-}" \
            || echo "Switching to ${command#appearance-} failed"
          echo "$(date +%T) appearance ${command#appearance-}"
          ;;
      esac
      rm -f "$request"
    done
    sleep 0.1
  done
}
capture_agent > "$OUTPUT_DIR/logs/capture-agent.log" 2>&1 &
AGENT_PID=$!

RETRY_ARGS=()
if [[ "${SLOW_MAC:-}" == 1 ]]; then
  RETRY_ARGS=(-retry-tests-on-failure -test-iterations 2)
  # A simulator that has just started keeps the Mac busy for minutes, and queries then time out.
  for _ in $(seq 1 24); do
    load="$(sysctl -n vm.loadavg | awk '{print int($2)}')"
    echo "$(date +%T) load $load of $(sysctl -n hw.ncpu) processors"
    [[ "$load" -lt "$(sysctl -n hw.ncpu)" ]] && break
    sleep 15
  done
fi

set +e
# How the guide video test answers iOS's notifications prompt (NK_NOTIFICATION_ANSWER=allow or deny).
export TEST_RUNNER_NK_NOTIFICATION_ANSWER="${NK_NOTIFICATION_ANSWER:-deny}"
# The prompt lab's burst mode (PROMPT_LAB_PARALLEL=N requests at once).
export TEST_RUNNER_PROMPT_LAB_PARALLEL="${PROMPT_LAB_PARALLEL:-}"
TEST_RUNNER_NK_CAPTURE_DIR="$OUTPUT_DIR/screenshots" xcodebuild test-without-building \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath "$DERIVED_DATA" \
  -resultBundlePath "$OUTPUT_DIR/TestResults.xcresult" \
  -parallel-testing-enabled NO \
  ${RETRY_ARGS[@]+"${RETRY_ARGS[@]}"} \
  ${ONLY_TESTING_ARGS[@]+"${ONLY_TESTING_ARGS[@]}"} \
  CODE_SIGNING_ALLOWED=NO \
  2>&1 | tee "$OUTPUT_DIR/logs/test.log"
TEST_STATUS=${PIPESTATUS[0]}
set -e

kill "$AGENT_PID" 2>/dev/null || true
wait "$AGENT_PID" 2>/dev/null || true
xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1 || true
rm -rf "$REQUEST_DIR"

EXTRA_DEVICE_LIST=()
if [[ -n "$EXTRA_DEVICES" ]]; then
  IFS=',' read -r -a EXTRA_DEVICE_LIST <<< "$EXTRA_DEVICES"
fi
for extra_name in ${EXTRA_DEVICE_LIST[@]+"${EXTRA_DEVICE_LIST[@]}"}; do
  extra_type="$(device_type_for "$extra_name")"
  if [[ -z "$extra_type" ]]; then
    echo "Skipping $extra_name: not available for $RUNTIME_NAME"
    continue
  fi
  extra_slug="$(echo "$extra_name" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/-$//')"
  EXTRA_UDID="$(xcrun simctl create "NeuralKey $extra_name" "$extra_type" "$RUNTIME_ID")"
  echo "Extra simulator: $extra_name, $EXTRA_UDID"
  prepare_simulator "$EXTRA_UDID"

  set +e
  TEST_RUNNER_NK_CAPTURE_DIR="$OUTPUT_DIR/screenshots/$extra_slug" xcodebuild test-without-building \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Debug \
    -destination "id=$EXTRA_UDID" \
    -derivedDataPath "$DERIVED_DATA" \
    -parallel-testing-enabled NO \
    ${ONLY_TESTING_ARGS[@]+"${ONLY_TESTING_ARGS[@]}"} \
    CODE_SIGNING_ALLOWED=NO \
    2>&1 | tee "$OUTPUT_DIR/logs/test-$extra_slug.log"
  extra_status=${PIPESTATUS[0]}
  set -e
  if [[ "$extra_status" -ne 0 && "$TEST_STATUS" -eq 0 ]]; then
    TEST_STATUS="$extra_status"
  fi

  xcrun simctl shutdown "$EXTRA_UDID" >/dev/null 2>&1 || true
  xcrun simctl delete "$EXTRA_UDID" >/dev/null 2>&1 || true
  EXTRA_UDID=""
done

echo "Captured screenshots:"
ls -laR "$OUTPUT_DIR/screenshots" || true
exit "$TEST_STATUS"
