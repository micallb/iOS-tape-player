# Handoff: package everything into one test release

A prompt for a fresh Claude Code session (December 20, 2026). Paste the block below as is.

```
Repo: micallb/iOS-tape-player (private; Spindle, an iOS cassette-player app). Goal: one new
build with ALL the unreleased work in it, which I (MB) can install and test on my phone.

1. Combine the open work on one new branch (or the branch this session is given). Don't
   merge any PR on GitHub.
   - Start from PR 7's head, claude/project-thread-x3zhc6 (Spindle Studio). It already
     contains the default branch claude/sharp-ptolemy-miu2v8, claude/spindle-cassette-labels-acdh
     (PR 7's base) and PR 6 (claude/project-thread-s8fda1).
   - Then merge in, one at a time: PR 1 claude/project-thread-0mgxlg, PR 3
     claude/project-thread-h1ntl4, PR 4 claude/project-thread-potrws, PR 5
     claude/project-thread-h10s5t and PR 2 claude/project-thread-tgbqxq.
   - Each conflicts with PR 7. Expect conflicts in AppSettings.swift, PhotoFace.swift,
     RootView.swift, SettingsView.swift, AcknowledgementsView.swift, CatalogView.swift and
     TapeCrate.swift. Resolve each so that both sides' changes survive. Read both PRs'
     descriptions first; Studio's additions to Settings, RootView and the catalog must stay.
   - Merge commits only: no rebase, no force-push.

2. Read docs/STUDIO_HANDOFF.md and docs/STUDIO.md first. Nothing in Spindle Studio
   (App/Sources/Studio/*) has ever been compiled: it was written and reviewed on Linux.
   So expect Swift build errors on the first build. Before building, read the new code
   for likely errors (Swift 5 mode, minimal strict concurrency, iOS 17 target, Xcode 27).
   Run `python3 scripts/check_studio_isolation.py`; it must pass.

3. Build and release with the repo's own process: the "Build IPA" workflow
   (.github/workflows/build.yml).
   - Run it with workflow_dispatch on the combined branch. That publishes a GitHub
     Release with Spindle.ipa and a SideStore/AltStore source.json.
   - The version is automatic, 1.29.<run number> (the last was 1.29.74). Don't edit
     versions by hand.
   - Mac minutes are metered on this private repo, so run nothing else, and don't re-run
     blindly. When a build fails, the workflow publishes a "ci-log" prerelease with
     errors.txt. Read it (gh api repos/micallb/ios-tape-player/releases/tags/ci-log,
     then the asset), fix every error it lists in one push, then run it again.
   - The commit message must not contain "[no release]".

4. Studio works in this release. There is no App Store account yet, so this sideloaded
   build is the real one. On PR 7's branch, build.yml already builds the StudioPhoneTest
   configuration, so the release has Settings › Developer › Studio Testing; Studio
   unlocked there turns Studio on (it starts on Free). Keep that through the merges: the
   combined build.yml must still say -configuration StudioPhoneTest and use
   StudioPhoneTest-iphoneos paths, and keep its check that the switch is in the app.
   Don't run the separate studio-phone-test.yml workflow; it isn't
   needed. The App Store build (appstore.yml) still can't contain the switch.
   docs/STUDIO.md, "Before the first App Store release", says what to change back later.

5. Report back:
   - the branch and its commits;
   - how each conflict was resolved;
   - what build errors were fixed;
   - the release tag and version;
   - the direct IPA link and the SideStore source link
     (https://github.com/micallb/iOS-tape-player/releases/latest/download/source.json);
   - install steps: back up first in Settings › Your tapes › Back up to Files…, then update
     in SideStore from the source, or add the IPA in SideStore/LiveContainer from Files.
     It has the same bundle ID, com.micallb.spindle, so it replaces the installed app.
     Then Settings › Developer › Studio Testing › Studio unlocked, and docs/STUDIO_TESTING.md
     for what to try.
```
