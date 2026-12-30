#!/bin/bash
# strip_frameworks.sh <Frameworks folder> <signing identity, empty for none>
# Takes the names of private functions out of the app's frameworks, which only a debugger reads: the app
# runs the same. They are 0.6 MB of the keyboard's framework (its dSYM keeps them), and 5 MB of Meta's
# SDKs when those are in the app.
# A build phase of the app calls it when archiving; scripts/ci/run_simulator_capture.sh can, for tests.
set -euo pipefail
FRAMEWORKS="$1"
IDENTITY="${2:-}"
[ -d "$FRAMEWORKS" ] || { echo "error: no frameworks in $FRAMEWORKS"; exit 1; }
size() { du -sk "$FRAMEWORKS" | cut -f1; }
BEFORE=$(size)
for FRAMEWORK in "$FRAMEWORKS"/*.framework; do
  BINARY="$FRAMEWORK/$(basename "$FRAMEWORK" .framework)"
  [ -f "$BINARY" ] || continue
  chmod u+w "$BINARY"
  # It says that the signature no longer fits: the framework is signed again below.
  xcrun strip -x -S "$BINARY" 2>/dev/null || { echo "error: could not strip $BINARY"; exit 1; }
  if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" --timestamp=none --preserve-metadata=identifier,entitlements,flags "$FRAMEWORK"
  fi
done
echo "Frameworks: $BEFORE KB, now $(size) KB"
