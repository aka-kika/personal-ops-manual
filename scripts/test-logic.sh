#!/bin/zsh
# The unit tests that need no window (OpsManualLogicTests: models, services, Connect, Drift,
# the inbox), run headless: no app starts and nothing shows on screen. The full suite
# (OpsManualTests) runs inside the app and opens its window, so it runs on a test Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate -q
log="$(mktemp -t opsm-logic-tests)"
if xcodebuild -project OpsManual.xcodeproj -scheme OpsManualLogic -configuration Debug \
     -derivedDataPath build/dd CODE_SIGN_IDENTITY="-" test > "$log" 2>&1; then
  grep -E "Executed [0-9]+ tests" "$log" | tail -1 | sed 's/^[[:space:]]*/test-logic: /'
else
  grep -E "error:|failed \(" "$log" | head -20
  echo "test-logic: FAILED (full log: $log)"; exit 1
fi
