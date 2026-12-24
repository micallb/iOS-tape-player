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
# The designer is split into its shell and one inspector file per workspace.
editor = "\n".join(read(f"App/Sources/Views/Editor/{name}.swift") for name in
                   ["TapeEditor", "TapeEditor+Cassette", "TapeEditor+Packaging", "TapeEditor+Contents"])
workbench = read("App/Sources/Views/Editor/TapeWorkbench.swift")
design = read("App/Sources/Views/Support/DesignSystem.swift")

# Expanded now playing for anyone without a stored choice; a stored one is kept.
check("var nowPlayingRibbon: RibbonSize = .expanded" in settings_model, "Now playing doesn't default to Expanded")
check('nowPlayingRibbon = d.string(forKey: "nowPlayingRibbon").flatMap(RibbonSize.init(rawValue:)) ?? .expanded' in settings_model,
      "A stored now playing size is no longer read back")

# Every preference Settings had is still on one of its pages, bound to the same setting.
# Crate buttons when closed and Tape EQ were retired on MB's review (always down the
# side; an EQ you couldn't hear on metal tapes).
for key in ["layoutMode", "foldToPlay", "unfoldToPause", "crateStyle", "playerStyle",
            "columnIn3D", "nowPlayingRibbon", "scrubNowPlaying", "versions",
            "autoReverse", "volume", "mechanicalSounds", "soundsFollowPlayer", "haptics", "motionLighting",
            "keepAwake", "pocketMode", "hiss", "wowFlutter", "matchRoomAppearance"]:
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
routes = read("App/Sources/Views/SettingsRoutes.swift")
check("ForEach(shownRoutes)" in settings_view and "SettingsRoute.allCases" in settings_view, "Settings' root doesn't list its pages from the route list")
settings_view = settings_view + routes
for page in ["Your listening space", "Display & controls", "Playback & sound", "Music & library",
             "Spindle Studio", "About & support"]:
    check(f'"{page}"' in settings_view, f"Settings has no {page} page")

# The designer: four workspaces, every group in one, a canvas that only moves on purpose.
groups = re.findall(r"case \.(\w+)(?:, \.(\w+))?: \[([^\]]*)\]", re.search(r"var groups: Set<EditorGroup> \{(.*?)\n    \}", workbench, re.S).group(1))
covered = set()
for a, b, body in groups:
    covered |= set(re.findall(r"\.(\w+)", body))
check(covered >= {"label", "shell", "packaging", "details", "sound"}, f"Editor groups without a workspace: { {'label','shell','packaging','details','sound'} - covered }")
check("var designsSheet" in editor and "Form { presetsGroup }" in editor, "Saved looks (Designs) lost their sheet")
check(".id(part)" not in editor and ".id(draft)" not in editor, "The designer remounts its preview on edits")
check("func show(" not in editor and "previewPart" not in editor, "The canvas still follows edits by itself")
assignments = re.findall(r"canvasView = ([^\n]+)", editor)
# The designer's place, restored after iOS ended Spindle (see EditorRestore), is a pick too.
check(all(a.strip() in ("EditorViewpoint.start(of: w)", "EditorViewpoint.view(canvasView, keptIn: workspace)", "face",
                        "State(initialValue: LookPart(rawValue: restore.canvasView) ?? .cassette)") for a in assignments)
      and re.search(r"func showFace\(_ face: LookPart\) \{\n        canvasView = face", editor)
      and editor.count("showFace(") == 2,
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

# The canvas: pinch and drag only on purpose, Fit puts it back, a new view starts whole.
check("MagnifyGesture()" in workbench and "private func fit()" in workbench, "The canvas lost pinch to zoom or Fit")
zoom_sets = re.findall(r"\bzoom = ([^\n]+)", workbench)
check(all(("pinchFrom" in z) or z.strip() in ("1",) or "action.direction" in z for z in zoom_sets),
      f"The canvas zoom is set somewhere other than a gesture or Fit: {zoom_sets}")
check(".onChange(of: view) { _, _ in fit() }" in workbench, "Picking another view doesn't start it whole")
check("accessibilityZoomAction" in workbench, "The canvas has no VoiceOver zoom")
objects = read("App/Sources/Views/Catalog/TapeObjects.swift")
check("if builtFor != tape.id {" in objects, "The case preview turns back to packed on every edit")

# Flows: one way on, real totals, honest empty states.
mix = read("App/Sources/Views/Editor/MixtapeBuilder.swift")
check('"Next: label your tape"' in mix and "sideLengths" in mix, "The mixtape builder lost its side totals or its Next")
flow = read("App/Sources/Views/Editor/NewTapeFlow.swift")
for route in ["Route.mixtape", "Route.appleMusic", "importing = true", "Route.podcast", "Route.library", "Route.imported",
              "PasteButton(payloadType: URL.self)", "Route.shared(link)", "Route.mixWith"]:
    check(route in flow, f"Record a tape lost {route}")
pods = read("App/Sources/Views/Catalog/PodcastViews.swift")
check('"No shows found"' in pods and "searched == query" in pods, "Podcast search has no honest no-results state")

# Undo is named steps, with no timer; actions are one step each; "View spine" hints.
history = read("App/Sources/Views/Editor/EditorHistory.swift")
check("timeIntervalSince" not in editor and "lastEditAt" not in editor and "0.8" not in history,
      "Undo still groups edits by time")
check("history.record(from: old, name: edit.name" in editor and 'history.undoName.map { "Undo \\($0)" }' in editor,
      "Undo isn't recorded or labelled as named steps")
for reset in ["Reset label", "Reset shell", "Reset packaging", "Reset sound", "Label design"]:
    check(f'step("{reset}")' in editor, f"{reset} isn't one named step")
check("hiddenChangeHint" in editor and 'Button("View \\(workspace.name(change.face).lowercased())")' in editor,
      "No hint offers a face that changed off screen")

# The rest of the plan: one tabletop accent, a way to see the tape while typing, the
# booklet's pages by tap, a search that found nothing, Settings search, in-place status.
catalog = read("App/Sources/Views/Catalog/CatalogView.swift")
check("Color.orange" not in catalog and ".tint(.orange)" not in catalog, "The crate still uses one-off orange")
check('Label("View preview"' in editor, "No way to see the tape while the keyboard is up")
booklet = read("App/Sources/Views/Catalog/Booklet.swift")
check('accessibilityLabel("Next page")' in booklet and "accessibilityAdjustableAction" in booklet,
      "The booklet can only be turned by swiping")
check("noResults" in catalog, "A search that finds nothing shows the new-tape card")
check(".searchable(text: $search" in read("App/Sources/Views/SettingsView.swift"), "Settings has no search")
for rel in ["App/Sources/Views/BackupViews.swift", "App/Sources/Studio/StudioExports.swift",
            "App/Sources/Studio/StudioUpsell.swift", "App/Sources/Views/Catalog/ImagineView.swift"]:
    check("StatusRow(state:" in read(rel), f"{rel} doesn't report its state in place")
check("guard recording[ep.id] == nil, recorded(ep) == nil" in pods, "An episode can be recorded twice")
check("static func stripHeight(expanded: Bool) -> CGFloat { expanded ? 150 : strip }" in read("App/Sources/Views/Deck/PhotoFace.swift"),
      "The expanded bar is shorter than its times need")

# The inspector, one module per workspace; essentials first, the rest one tap away.
for name, marker in [("TapeEditor+Cassette", "var labelGroup"), ("TapeEditor+Cassette", "var shellGroup"),
                     ("TapeEditor+Packaging", "var packagingGroup"), ("TapeEditor+Contents", "var detailsGroup"),
                     ("TapeEditor+Contents", "var soundGroup")]:
    check(marker in read(f"App/Sources/Views/Editor/{name}.swift"), f"{marker} isn't in {name}.swift")
check('DisclosureGroup("Paper, colours and side words"' in editor and 'DisclosureGroup("Hubs, tape, window and screws"' in editor,
      "The label and shell no longer keep their finer controls one tap away")
for named in ["Palette", "Readable lettering", "Soft backing", "Copy side B's label"]:
    check(f'step("{named}' in editor, f"{named} isn't one named undo step")

# MB's 1.29.91 feedback: Studio options say so, the room tile opens rooms, the crop
# controls fit, the 3D case fits its canvas, the P-140 door swings from the right.
check("disabled(!lookAllowed)" not in editor and editor.count("studioOnly(!lookAllowed)") >= 6,
      "A Studio option in the designer is greyed out without saying why")
check(editor.count('studioNote("') >= 6, "A Studio section in the designer doesn't say it needs Studio")
sv = read("App/Sources/Views/SettingsView.swift")
check("navigationDestination(isPresented: $showingRooms) { RoomPicker().pushedPage() }" in sv and "showingRooms = true" in sv,
      "The room tile in Settings can still open the player")
check("geo.size.height - controls - 32" in read("App/Sources/Views/Editor/CoverCropper.swift"),
      "The crop square doesn't leave room for its zoom row")
check("geo.size.height * 0.72" in workbench, "The 3D case isn't given an upright box in the canvas")
check('"sports84": PlayerMechanics(door: [0.024, 0.35, 0.885, 0.528], hinge: .right' in read("App/Sources/Model/PlayerMechanics.swift"),
      "The P-140 Sports door hangs from the wrong side")

# MB's screen-recording review (1.29.92): controls in reach at the bottom and right, one
# scrolling list in the editor, fitted previews, one Play on the tape card, defaults.
sources = []
for dirpath, _, files in os.walk(os.path.join(ROOT, "App", "Sources")):
    for name in files:
        if name.endswith(".swift"):
            sources.append((name, open(os.path.join(dirpath, name), encoding="utf-8").read()))
for name, text in sources:
    for top in ["placement: .cancellationAction", "placement: .confirmationAction", "placement: .primaryAction",
                "placement: .topBarTrailing", "placement: .topBarLeading"]:
        check(top not in text, f"{name} still puts a button in the top bar ({top})")
editor_shell = read("App/Sources/Views/Editor/TapeEditor.swift")
check(".toolbar(.hidden, for: .navigationBar)" in editor_shell and ".interactiveDismissDisabled()" in editor_shell,
      "The tape editor can still be dragged shut or keeps a bar along the top")
check(re.search(r"safeAreaInset\(edge: \.bottom, spacing: 0\) \{\s*if !keyboardUp \{ bottomBar\(", editor_shell) is not None
      and "workbenchBar" not in editor_shell,
      "The editor's Cancel and Done aren't pinned at the bottom")
catalog = read("App/Sources/Views/Catalog/CatalogView.swift")
check(".fullScreenCover(item: $editing" in catalog and ".fullScreenCover(isPresented: $showNew)" in catalog,
      "Editing or making a tape still opens as a drawer")
check('"Load & play"' not in catalog.split("struct TapeDetails")[1].split("// MARK: - Rack")[0]
      and 'Label("Liner notes", systemImage: "doc.richtext")' in catalog,
      "The tape card still offers Load & play beside Load, or its liner notes button has no words")
check("SideColumn(geo.safeAreaInsets)" in catalog and "crateControls" not in catalog,
      "The crate buttons aren't always down the side")
check("ScrollView" not in workbench, "A canvas view scrolls inside the editor's own scrolling")
check("case .contents: [.inside, .cassette]" in workbench and "JCardInsidePrint(tape: tape)" in workbench,
      "Contents' Songs isn't the fitted inside panel")
check("geo.size.width / 1016" in workbench, "The J-card back isn't fitted whole with its spine and front")
settings_model = read("App/Sources/Model/AppSettings.swift")
for default in ["var foldToPlay = false", "var autoReverse: AutoReverseMode = .once", "var hiss: Double = 0.25",
                "var wowFlutter: Double = 0.05", "var soundsFollowPlayer = true"]:
    check(default in settings_model, f"The default {default} is missing")
check("enum CrateControls" not in settings_model, "The crate buttons setting is still there")
check('PercentSlider(title: "Level", value: $s.mechanicalSounds) {' in sv, "The Level slider doesn't play a preview")
check("labelMaker" not in read("App/Sources/Views/Support/Lettering.swift"), "A label maker lettering is still drawn")
check("Use the room's type and colours" in sv, "The room appearance toggle doesn't say what it does")
check("ControlColumn(" in read("App/Sources/Views/Deck/PhotoFace.swift") and not os.path.exists(os.path.join(ROOT, "App/Sources/Views/Deck/EdgeDrawer.swift")),
      "The player's controls aren't one column down the right side, or the slide-out drawer is back")
check('.sheetBottom(close: "Done")' in sv, "Settings' Done isn't the pane's round close key")

# MB, 1.29.96: a design survives a fold or unfold; the control column is the user's to
# reorder and trim, today's order the default.
check("if !finished { keepPlace() }" in editor_shell and "reopenDesignerIfLeft()" in catalog,
      "A fold or unfold can still lose an open design")
check("struct ControlColumnSettings" in sv and "columnOrder" in settings_model and "columnHidden" in settings_model,
      "The control column can't be reordered or trimmed in Settings")

# MB, after 1.29.96: shelf order can be set by hand; another app's recording pauses a tape.
check("ShelfDropTarget(tape: tape)" in catalog and "struct ShelfArranger" in catalog and "func move(_ id: UUID, to target: UUID)" in read("App/Sources/Model/TapeLibrary.swift"),
      "The shelf order can't be arranged by hand")
deck_src = read("App/Sources/Deck/DeckController.swift")
check("silenceSecondaryAudioHintNotification" in deck_src and "exclusiveAudio" in deck_src,
      "Another app's recording only turns a tape down instead of pausing it")

# MB, after 1.29.96 (liner notes and booklet screens): one switch shape, no status over a
# pane, the close key in the right-hand column, no stacked or ghosted controls, a felt mat
# rather than a see-through box, no IN PLAYER badge, Play and its neighbours a normal height.
player_face = read("App/Sources/Views/Deck/PlayerFace.swift")
objects = read("App/Sources/Views/Catalog/TapeObjects.swift")
check("struct PaneSwitch" in design and "PaneSwitch(selection: $look" in player_face and 'Text("Case & booklet").tag' not in player_face,
      "Songs / Case & booklet is still the system's segmented control")
sheet_mod = design[design.index("private struct SheetBottom"):design.index("func sheetBottom(")]
check(".statusBarHidden()" in sheet_mod and ".persistentSystemOverlays(.hidden)" in sheet_mod,
      "Panes still show the clock and Wi-Fi")
check("safeAreaInset(edge: .trailing" in sheet_mod and "SideColumn(geo.safeAreaInsets)" in sheet_mod,
      "A pane's close key isn't in the right-hand column")
close_src = design[design.index("struct SheetCloseButton"):design.index("private struct SheetBottom")]
check(".shadow(" not in close_src, "The close key still carries a halo")
check(".intoSideColumn()" not in player_face, "The songs' J-card still runs in under the camera")
check("Color.black.opacity(0.72)" not in objects and "struct ReadingMat" in objects and "reading == nil" in objects,
      "The J-card and booklet reader is still a see-through box over ghosted buttons")
check("xmark.circle.fill" not in objects and "xmark.circle.fill" not in read("App/Sources/Views/Deck/PlayerObject3D.swift"),
      "A haloed close key is still drawn")
check("InPlayerTag" not in catalog and "EmptySlot(" in catalog,
      "The tape in the deck doesn't leave an empty slot in the crate")
check("static let keyHeight: CGFloat = 36" in catalog, "Play, Liner notes and More are still tall")

# MB, after 1.29.96: the ChatGPT prompt designs for the music on Spindle's base, in two
# modes, and fills the cassette's own settings, checked on the way in.
imagine = read("App/Sources/Model/Imagine.swift")
check("enum ImagineStyle" in imagine and "case .designed: return designedPrompt" in imagine and "originalPrompt(" in imagine,
      "The ChatGPT prompt has no Designed for this tape / Original release modes")
check("THREE DIRECTIONS" in imagine and "SPINDLE'S BASE" in imagine and "static func applyLook" in imagine
      and 'applyLook(d["look"]' in imagine, "The designed prompt or its checked look block is missing")
check("ImagineStyle.storageKey" in read("App/Sources/Views/Catalog/ImagineView.swift"),
      "The ChatGPT screen can't choose what ChatGPT makes")

# MB, after the ChatGPT prompt: one short column of controls for every player, no bar or
# big keys round the machine, doors that open toward you, the loaded tape's spine under it.
photo = read("App/Sources/Views/Deck/PhotoFace.swift")
column = read("App/Sources/Views/Deck/ControlColumn.swift")
mechanics = read("App/Sources/Model/PlayerMechanics.swift")
check("var columnIn3D = false" in settings_model, "The player's keys should be off beside the 3D player by default")
check("transport: !spatial || settings.columnIn3D" in photo, "The player's keys aren't always in the column in 2D")
check(photo.count("SourceStrip(") == 1 and "if nowPlayingOut" in photo, "A now playing bar stands under the machine again")
check("PhotoKeyColumn" not in photo and "TapeSpine(tape: tape, loaded: true)" in photo,
      "The machine still has its own floating keys, or no spine under it")
check("case settings, tapes, keys, record, views, nowPlaying" in column, "The control column has grown again")
check("static let column: [KeyFunction] = [.play, .fastForward, .rewind, .stop]" in mechanics,
      "The player's keys in the column aren't the four of the Hotline")

# Back and Close never in one place: every page pushed under Settings has the pane draw both.
check("pane.pages.last" in sheet_mod, "A pane doesn't draw its own Back key under Close")
for rel in ["App/Sources/Views/SettingsView.swift", "App/Sources/Studio/StudioSettingsView.swift",
            "App/Sources/Studio/LookSettingsView.swift"]:
    text = read(rel)
    for m in re.finditer(r"NavigationLink \{\s*(.+?)\s*\} label|navigationDestination\([^)]*\) \{\s*(.+)\s*\}\n", text):
        page = (m.group(1) or m.group(2)).strip()
        check(".pushedPage()" in page, f"{rel}: {page[:50]} would show the system's Back under the close key")

# No blue, underlined words: our own button styles, not iOS's plain or borderless ones.
for folder, _, names in os.walk(os.path.join(ROOT, "App/Sources")):
    for name in names:
        if name.endswith(".swift"):
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                check(re.search(r"buttonStyle\(\.(plain|borderless)\)", f.read()) is None,
                      f"{name} uses a button style iOS underlines")

# ChatGPT is in the designer's bottom bar; a new tape has three sources.
bar = editor[editor.index("func bottomBar("):editor.index("var chatNote")]
check("Make with ChatGPT" in bar and "Import from ChatGPT" in bar, "ChatGPT's two buttons aren't in the editor's bar")
flow = read("App/Sources/Views/Editor/NewTapeFlow.swift")
menu = flow[flow.index("var body: some View"):flow.index('.navigationTitle("Record a tape")')]
check(set(re.findall(r'row\("[^"]+", "([^"]+)"', menu)) == {"Apple Music", "Files", "Apple Podcasts"},
      "Record a tape offers more than Apple Music, Files and Apple Podcasts")

# Shared controls keep a 44-point hit area.
check("static let hit: CGFloat = 44" in design, "The shared hit area isn't 44 points")
check("minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit" in design, "IconButton doesn't keep the 44-point hit area")

if problems:
    print("App-wide UX checks failed:")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("App-wide UX checks passed.")
