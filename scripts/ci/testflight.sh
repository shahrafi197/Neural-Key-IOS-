#!/usr/bin/env bash
# Builds the app for the App Store and uploads it to TestFlight (.github/workflows/testflight.yml).
# Without the secrets it only builds, unsigned, to show that the code compiles, and then fails with
# the names of the missing ones. This repository and its logs are public: print no secret, and keep
# no ipa as an artifact (the app's Firebase settings are inside it).
set -euo pipefail

BUNDLE_ID=com.neuralkey.app.ai.keyboard
PLIST=NeuralKey/GoogleService-Info.plist
SECRETS=(APP_STORE_CONNECT_ISSUER_ID APP_STORE_CONNECT_KEY_IDENTIFIER APP_STORE_CONNECT_PRIVATE_KEY CERTIFICATE_PRIVATE_KEY GOOGLE_SERVICE_INFO)

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2"; }
# Reads a JSON list and prints an expression of `d` for it.
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

MISSING=()
for NAME in "${SECRETS[@]}"; do
  [[ -n "${!NAME:-}" ]] || MISSING+=("$NAME")
done
if (( ${#MISSING[@]} > 0 )); then
  echo "Missing secrets: ${MISSING[*]}. Building without signing; nothing is uploaded."
  xcodebuild build -project NeuralKey.xcodeproj -scheme NeuralKey -configuration Release \
    -destination "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO > build.log 2>&1 \
    || { grep -E "error:|BUILD FAILED" build.log | sort -u | head -20; exit 1; }
  tail -3 build.log
  echo "::error::The code compiles, but nothing was uploaded. Missing secrets: ${MISSING[*]}"
  exit 1
fi

echo "== Secrets"
# Every wrong one is named at once, by what kind of text it holds, never by the text itself.
kind() {
  case "$1" in
    *"<plist"*) echo "a plist file" ;;
    *"BEGIN "*"PRIVATE KEY"*) echo "a private key" ;;
    *"BEGIN "*|ssh-*) echo "a public key or certificate" ;;
    *clip*|*USERPROFILE*|*ssh-keygen*) echo "the command, not what it copies" ;;
    *project_info*|"{"*) echo "a JSON file" ;;
    *GoogleService*|*AuthKey*) echo "a file name or link, not what is in the file" ;;
    [A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9]) echo "a key ID" ;;
    *????????-????-????-????-????????????*) echo "an issuer ID with more text around it" ;;
    *GOOGLE_APP_ID*|*API_KEY*) echo "the plist's text without its tags" ;;
    *) echo "something else" ;;
  esac
}
WRONG=()
wrong() { WRONG+=("$1"); echo "::error::$1 should be $2, but it holds $(kind "${!1}")."; }
is_key() { printf '%s\n' "$1" | tr -d '\r' | openssl pkey -noout 2> /dev/null; }

# A copied ID can bring spaces or a line break along.
APP_STORE_CONNECT_ISSUER_ID=$(tr -d '[:space:]' <<< "$APP_STORE_CONNECT_ISSUER_ID")
APP_STORE_CONNECT_KEY_IDENTIFIER=$(tr -d '[:space:]' <<< "$APP_STORE_CONNECT_KEY_IDENTIFIER")
[[ "$APP_STORE_CONNECT_ISSUER_ID" =~ ^[0-9a-fA-F-]{36}$ ]] || wrong APP_STORE_CONNECT_ISSUER_ID "the issuer ID (36 characters)"
[[ "$APP_STORE_CONNECT_KEY_IDENTIFIER" =~ ^[A-Z0-9]{10}$ ]] || wrong APP_STORE_CONNECT_KEY_IDENTIFIER "the key ID (10 characters)"
is_key "$APP_STORE_CONNECT_PRIVATE_KEY" || wrong APP_STORE_CONNECT_PRIVATE_KEY "the text of the .p8 file"
[[ "$CERTIFICATE_PRIVATE_KEY" != *"OPENSSH PRIVATE KEY"* ]] && is_key "$CERTIFICATE_PRIVATE_KEY" \
  || wrong CERTIFICATE_PRIVATE_KEY "an RSA private key in PEM format"
# The file in this repository is a placeholder. The secret is the app's own file, as text or base64.
if [[ "$GOOGLE_SERVICE_INFO" == *"<plist"* ]]; then
  printf '%s\n' "$GOOGLE_SERVICE_INFO" > "$PLIST"
else
  printf '%s' "$GOOGLE_SERVICE_INFO" | tr -d '[:space:]' | base64 --decode > "$PLIST" 2> /dev/null || true
fi
[[ "$(plist BUNDLE_ID "$PLIST" 2> /dev/null)" == "$BUNDLE_ID" ]] \
  || wrong GOOGLE_SERVICE_INFO "the text of this app's GoogleService-Info.plist"
(( ${#WRONG[@]} == 0 )) || exit 1
if git diff --quiet -- "$PLIST"; then echo "::error::GOOGLE_SERVICE_INFO is the placeholder."; exit 1; fi

echo "== Apple setup"
python3 -m venv "$RUNNER_TEMP/tools"
"$RUNNER_TEMP/tools/bin/pip" install --quiet codemagic-cli-tools==0.73.4
export PATH="$RUNNER_TEMP/tools/bin:$PATH"
APP_ID=$(app-store-connect apps list --bundle-id-identifier "$BUNDLE_ID" --strict-match-identifier --json | json "d[0]['id'] if d else ''")
[[ -n "$APP_ID" ]] || { echo "::error::The App Store Connect key does not see the app $BUNDLE_ID."; exit 1; }

echo "== Signing"
# Fresh App Store profiles every time, so they carry what the App IDs have now (App Group, push).
for PROFILE in $(app-store-connect profiles list --type IOS_APP_STORE --json \
    | json "' '.join(p['id'] for p in d if p['attributes']['name'].startswith('Neural Key'))"); do
  app-store-connect profiles delete "$PROFILE" > /dev/null
done
keychain initialize
app-store-connect fetch-signing-files "$BUNDLE_ID" --type IOS_APP_STORE --create --certificate-key=@env:CERTIFICATE_PRIVATE_KEY
keychain add-certificates
xcode-project use-profiles

echo "== Build number"
# One more than the highest of any version, builds still processing included.
BUILD=$(app-store-connect builds list --app-id "$APP_ID" --json \
  | json "1 + max([int(b['attributes']['version']) for b in d if b['attributes']['version'].isdigit()] or [0])")
agvtool new-version -all "$BUILD" > /dev/null
echo "Build $BUILD"

echo "== Build"
# No Gemini key in a build that leaves CI: the app gets it from Remote Config.
xcode-project build-ipa --project NeuralKey.xcodeproj --scheme NeuralKey --config Release

echo "== Check the ipa"
IPA=$(ls build/ios/ipa/*.ipa)
rm -rf "$RUNNER_TEMP/ipa" && mkdir "$RUNNER_TEMP/ipa" && unzip -q "$IPA" -d "$RUNNER_TEMP/ipa"
APP=$(ls -d "$RUNNER_TEMP"/ipa/Payload/*.app)
VERSION="$(plist CFBundleShortVersionString "$APP/Info.plist") ($(plist CFBundleVersion "$APP/Info.plist"))"
[[ "$(plist CFBundleIdentifier "$APP/Info.plist")" == "$BUNDLE_ID" ]]
[[ "$(plist CFBundleVersion "$APP/Info.plist")" == "$BUILD" ]]
# Building turns the file into a binary property list, so compare what is in it.
python3 - "$APP/GoogleService-Info.plist" "$PLIST" <<'EOF'
import plistlib, sys
built, ours = (plistlib.load(open(p, "rb")) for p in sys.argv[1:])
sys.exit(0 if built == ours else "The ipa has other Firebase settings.")
EOF
for BUNDLE in "$APP" "$APP"/PlugIns/*.appex; do
  codesign -d --entitlements - --xml "$BUNDLE" 2>/dev/null > "$RUNNER_TEMP/entitlements.plist"
  grep -q "group.com.neuralkey.aikeyboard" "$RUNNER_TEMP/entitlements.plist" \
    || { echo "::error::$(basename "$BUNDLE") has no App Group."; exit 1; }
done

echo "== Upload $VERSION"
app-store-connect publish --path "$IPA"
echo "::notice::Uploaded $VERSION to App Store Connect. TestFlight shows it once Apple has processed it."
