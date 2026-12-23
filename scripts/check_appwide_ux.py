#!/usr/bin/env python3
"""Source checks for the app-wide UX pass: the tape designer's workbench, Settings as a
control center, the shared design layer and Expanded now playing by default.

No build needed. It checks that every preference Settings had is still reachable, that
the designer's canvas only moves when the listener picks a view, that every workspace
has its controls, and that shared controls keep a 44-point hit area. Exits non-zero
with a list of what's wrong.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
problems = []


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def check(ok, what):
    if not ok:
        problems.append(what)


settings_model = read("App/Sources/Model/AppSettings.swift")
settings_view = read("App/Sources/Views/SettingsView.swift")
editor = read("App/Sources/Views/Editor/TapeEditor.swift")
workbench = read("App/Sources/Views/Editor/TapeWorkbench.swift")
design = read("App/Sources/Views/Support/DesignSystem.swift")

# Expanded now playing for anyone without a stored choice; a stored one is kept.
check("var nowPlayingRibbon: RibbonSize = .expanded" in settings_model, "Now playing doesn't default to Expanded")
check('d.string(forKey: "nowPlayingRibbon").flatMap(RibbonSize.init(rawValue:))' in settings_model,
      "A stored now playing size is no longer read back")
check("if s.nowPlayingInDrawer {\n                        Picker(\"Now playing bar\"" not in settings_view,
      "The now playing size should show whether or not the bar is in the drawer")

# Every preference Settings had is still on one of its pages, bound to the same setting.
for key in ["layoutMode", "foldToPlay", "unfoldToPause", "crateControls", "crateStyle", "playerStyle",
            "keysInDrawer", "nowPlayingInDrawer", "nowPlayingRibbon", "scrubNowPlaying", "versions",
            "autoReverse", "volume", "mechanicalSounds", "soundsFollowPlayer", "haptics", "motionLighting",
            "keepAwake", "pocketMode", "hiss", "wowFlutter", "tapeEQ", "matchRoomAppearance"]:
    check(f"$s.{key}" in settings_view, f"Settings lost the control for {key}")
for route in ["PlayerPicker(onPick:", "RoomPicker()", "SoundEffectsSettings()", "MusicAccessSection()",
              "BackupSection()", "TipJarSection()", "StudioSettingsView()", "AppIconPicker()",
              "CrateMaterialPicker()", "StudioLightingView()"]:
    check(route in settings_view, f"Settings lost its way to {route}")
check("#if SPINDLE_STUDIO_PHONE_TEST" in settings_view and "StudioTestingView()" in settings_view,
      "The developer section must stay compiled into the phone-test build only")
for effect in ["settings.hiss", "settings.volume", "settings.tapeEQ", "settings.mechanicalSounds", "settings.mutedSounds",
               "settings.soundsFollowPlayer", "settings.haptics", "settings.pocketMode", "settings.playerID"]:
    check(f".onChange(of: {effect})" in settings_view, f"Settings no longer applies {effect} live")
for page in ["Your listening space", "Display & controls", "Playback & sound", "Music & library",
             "Spindle Studio", "About & support"]:
    check(f'"{page}"' in settings_view, f"Settings has no {page} page")

# The designer: four workspaces, every group in one, a canvas that only moves on purpose.
groups = re.findall(r"case \.(\w+)(?:, \.(\w+))?: \[([^\]]*)\]", re.search(r"var groups: Set<EditorGroup> \{(.*?)\n    \}", workbench, re.S).group(1))
covered = set()
for a, b, body in groups:
    covered |= set(re.findall(r"\.(\w+)", body))
check(covered >= {"label", "shell", "packaging", "details", "sound"}, f"Editor groups without a workspace: { {'label','shell','packaging','details','sound'} - covered }")
check("private var designsSheet" in editor and "Form { presetsGroup }" in editor, "Saved looks (Designs) lost their sheet")
check(".id(part)" not in editor and ".id(draft)" not in editor, "The designer remounts its preview on edits")
check("func show(" not in editor and "previewPart" not in editor, "The canvas still follows edits by itself")
assignments = re.findall(r"canvasView = ([^\n]+)", editor)
check(all(a.strip() in ("w.views[0]", "workspace.views[0] }") for a in assignments),
      f"The canvas view is changed somewhere other than an explicit pick: {assignments}")
check('Button("Discard changes", role: .destructive)' in editor and "if draft != opened" in editor,
      "Cancel doesn't ask before discarding changes")
check("draft.shell = design.shell" not in editor, "Choosing a label still changes the shell")
for field in ["linkedBinding", "labelBinding", "sideField(\\.ink)", "palettes", "readabilityRow", "hubsRow",
              "\\.ribbon", "\\.windowFrame", "\\.screws", "\\.typeName", "coverRows", "jcardBinding", "\\.jcardAccent",
              "\\.jcardFormat", "\\.inside", "\\.dedication", "linerNotes", "\\.backLayout", "\\.recorded",
              "\\.releaseYear", "\\.imprint", "\\.catalogNumber", "\\.casePlastic", "\\.caseTint", "\\.tray",
              "\\.trayColor", "\\.spineText", "\\.spineColor", "minutesPerSide", "splitBinding", "originalSection",
              "trackSection(.a)", "trackSection(.b)", "studioLook.sounds"]:
    check(field in editor, f"The designer lost {field}")

# Shared controls keep a 44-point hit area.
check("static let hit: CGFloat = 44" in design, "The shared hit area isn't 44 points")
check("minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit" in design, "IconButton doesn't keep the 44-point hit area")

if problems:
    print("App-wide UX checks failed:")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("App-wide UX checks passed.")
