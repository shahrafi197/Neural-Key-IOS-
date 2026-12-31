"""Splits the UI tests named in .github/ui-tests.txt into parts, one Mac each, and prints those
that no Mac has run yet: python3 plan_ui_tests.py <round> <file with the names of finished jobs>"""
import json
import re
import sys

MACS = ["macos-26-intel"]  # Xcode 26.6 or later (the Facebook SDK). macos-26 and xcode-27 never had one free.
PER_PART = 6
# These run first, in parts of their own.
FIRST = [["test100ToneNamesInKeyboardLanguage"],
         ["test101KeyboardStopsAreLogged", "test102RussianKeyboardStaysOpen", "test45LanguagePacks", "test13WordPrediction"]]
# Live services (this copy has no AI key, live ads or Firebase project), and tools that aren't tests.
LEFT_OUT = {"test98PromptLab", "test18ImproveLive", "test19ExtensionImprove", "test48LiveAds", "test35NativeComparison",
            "test78LiveGuideVideosAllLanguages"}
# iOS asks about notifications once per install, so each of these gets a part without the others.
ASKS = ["test94PermissionsThenVideoThenAd", "test65AfterSetupVideoAfterPrompt", "test54NotificationPromptThenAd",
        "test61FullAccessTripPromptThenAd", "test79PushAndWelcomeAfterAd", "test95TrackingQuestionBeforeAds",
        "test96TrackingAllowed", "test53FullAccessInOneTrip"]

tests = {}
for name in ("ScreenCaptureTests", "PremiumPurchaseTests"):
    for test in re.findall(r"func (test\w+)\(", open(f"NeuralKeyUITests/{name}.swift").read()):
        tests[test] = f"NeuralKeyUITests/{name}/{test}"

lines = [l.strip() for l in open(".github/ui-tests.txt") if l.strip() and not l.startswith("#")]
passed = {l[1:] for l in lines if l.startswith("-")}
wanted = [l for l in lines if not l.startswith("-")]
if wanted == ["all"]:
    wanted = [t for t in tests if t not in LEFT_OUT | passed]
missing = [t for t in wanted if t not in tests]
if missing:
    sys.exit(f"No such tests: {missing}")

parts = [[t for t in part if t in wanted] for part in FIRST]
parts = [part for part in parts if part]
rest = [t for t in wanted if not any(t in part for part in parts)]
asks = [t for t in ASKS if t in rest]
if rest:
    count = max(-(-len(rest) // PER_PART), len(asks))
    others = [[] for _ in range(count)]
    for index, test in enumerate(asks + [t for t in rest if t not in asks]):
        others[index % count].append(test)
    parts += others

turn = int(sys.argv[1])
ran = {int(n) for n in re.findall(r"UI tests part (\d+) \(", open(sys.argv[2]).read())}
left = [{"number": i, "mac": MACS[(i + turn - 2) % len(MACS)], "tests": ",".join(tests[t] for t in p)}
        for i, p in enumerate(parts, 1) if i not in ran]
print("parts=" + json.dumps(left))
