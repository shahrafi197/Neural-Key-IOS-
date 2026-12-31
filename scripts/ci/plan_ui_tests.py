"""Splits the UI tests named in .github/ui-tests.txt into parts, one Mac each, and prints those
that no Mac has run yet: python3 plan_ui_tests.py <round> <file with the names of finished jobs>"""
import json
import re
import sys

MACS = ["macos-26-intel", "xcode-27", "macos-26"]  # The Facebook SDK needs Xcode 26.6 or later.
PER_PART = 10
# Live services (this copy has no AI key or live ads), and tools that aren't tests.
LEFT_OUT = {"test98PromptLab", "test18ImproveLive", "test19ExtensionImprove", "test48LiveAds", "test35NativeComparison"}
# iOS asks about notifications once per install, so each of these gets a part without the others.
ASKS = ["test94PermissionsThenVideoThenAd", "test65AfterSetupVideoAfterPrompt", "test54NotificationPromptThenAd",
        "test61FullAccessTripPromptThenAd", "test79PushAndWelcomeAfterAd", "test95TrackingQuestionBeforeAds",
        "test96TrackingAllowed", "test53FullAccessInOneTrip"]

tests = {}
for name in ("ScreenCaptureTests", "PremiumPurchaseTests"):
    for test in re.findall(r"func (test\w+)\(", open(f"NeuralKeyUITests/{name}.swift").read()):
        tests[test] = f"NeuralKeyUITests/{name}/{test}"

wanted = [l.strip() for l in open(".github/ui-tests.txt") if l.strip() and not l.startswith("#")]
if wanted == ["all"]:
    wanted = [t for t in tests if t not in LEFT_OUT]
missing = [t for t in wanted if t not in tests]
if missing:
    sys.exit(f"No such tests: {missing}")

count = max(1, -(-len(wanted) // PER_PART))
asks = [t for t in ASKS if t in wanted]
count = max(count, min(len(asks), 8) if len(wanted) > 8 else count)
parts = [[] for _ in range(count)]
for index, test in enumerate(asks + [t for t in wanted if t not in asks]):
    parts[index % count].append(tests[test])

turn = int(sys.argv[1])
ran = {int(n) for n in re.findall(r"UI tests part (\d+) \(", open(sys.argv[2]).read())}
left = [{"number": i, "mac": MACS[(i + turn) % len(MACS)] if count > 1 else MACS[(turn - 1) % len(MACS)], "tests": ",".join(p)}
        for i, p in enumerate(parts, 1) if i not in ran]
print("parts=" + json.dumps(left))
