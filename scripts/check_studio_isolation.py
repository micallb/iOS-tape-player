#!/usr/bin/env python3
"""Source checks that keep the Studio phone-test switch out of every real build.

  * SPINDLE_STUDIO_PHONE_TEST is defined in project.yml for the StudioPhoneTest
    configuration only, never in base, Debug or Release settings, and the App Store
    flavour (appstore.yml) takes it away there too.
  * Every Swift file that mentions the test provider or the test switch is wholly inside
    `#if SPINDLE_STUDIO_PHONE_TEST`, apart from the guarded hooks listed below.
  * Only studio-phone-test.yml and the sideload build (build.yml, which ships with the
    switch until Spindle is on the App Store) build StudioPhoneTest. The App Store
    workflow never names that configuration.

Run from the repository root: python3 scripts/check_studio_isolation.py
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FLAG = "SPINDLE_STUDIO_PHONE_TEST"
TEST_SYMBOLS = ["PhoneTestStudioProvider", "StudioTestingView", "StudioTestMode", "studioTest."]
problems = []


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


# project.yml: the flag only under configs: StudioPhoneTest.
project = read("project.yml")
for i, line in enumerate(project.splitlines()):
    if FLAG in line and "SWIFT_ACTIVE_COMPILATION_CONDITIONS" in line:
        before = "\n".join(project.splitlines()[max(0, i - 3):i])
        if "StudioPhoneTest:" not in before:
            problems.append(f"project.yml:{i + 1}: {FLAG} set outside the StudioPhoneTest configuration")
if "StudioPhoneTest: release" not in project:
    problems.append("project.yml: the StudioPhoneTest configuration is missing")
appstore = read("appstore.yml")
if FLAG in appstore:
    problems.append("appstore.yml must never mention the phone-test flag")
if not re.search(r"StudioPhoneTest:\s*\n\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS: \$\(inherited\) APPSTORE", appstore):
    problems.append("appstore.yml: StudioPhoneTest must be overridden to drop the test flag")

# Swift: test symbols only inside #if FLAG blocks.
for dirpath, _, files in os.walk(os.path.join(ROOT, "App", "Sources")):
    for name in files:
        if not name.endswith(".swift"):
            continue
        path = os.path.join(dirpath, name)
        rel = os.path.relpath(path, ROOT)
        depth = []  # stack of booleans: inside a FLAG branch?
        with open(path, encoding="utf-8") as f:
            for n, line in enumerate(f, 1):
                s = line.strip()
                if s.startswith("#if"):
                    depth.append(FLAG in s and "!" not in s.split(FLAG)[0][-2:])
                elif s.startswith("#else") or s.startswith("#elseif"):
                    if depth:
                        depth[-1] = False
                elif s.startswith("#endif"):
                    if depth:
                        depth.pop()
                elif not s.startswith("//"):
                    inside = any(depth)
                    if not inside and any(sym in line for sym in TEST_SYMBOLS):
                        problems.append(f"{rel}:{n}: test-switch code outside #if {FLAG}")

# Workflows: the App Store workflow never builds that configuration. The sideload build
# (build.yml) does, until Spindle is on the App Store; see docs/STUDIO.md.
wf = os.path.join(ROOT, ".github", "workflows")
for name in os.listdir(wf):
    text = read(os.path.join(".github", "workflows", name))
    if "StudioPhoneTest" in text and name not in ("studio-phone-test.yml", "build.yml", "marketing-capture.yml"):
        problems.append(f".github/workflows/{name}: names the StudioPhoneTest configuration")
    if name in ("build.yml", "appstore.yml") and FLAG in text:
        problems.append(f".github/workflows/{name}: sets the phone-test flag")
if "workflow_dispatch" not in read(".github/workflows/studio-phone-test.yml") or \
        re.search(r"^\s*push:", read(".github/workflows/studio-phone-test.yml"), re.M):
    problems.append("studio-phone-test.yml must run by hand only (workflow_dispatch, no push trigger)")

if problems:
    print("Studio isolation check FAILED:")
    for p in problems:
        print("  " + p)
    sys.exit(1)
print("Studio isolation check passed: the phone-test switch is confined to StudioPhoneTest.")
