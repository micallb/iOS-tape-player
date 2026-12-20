# Testing Spindle Studio on the phone

The phone-test build is Spindle with one extra screen, Settings › Developer › Studio
Testing, which sets what the Studio entitlement reports. No money moves and no receipt is
made. Release and App Store builds don't contain the switch (see docs/STUDIO.md, "Build
isolation").

## Getting the build

Until Spindle is on the App Store, the regular sideloaded release (Build IPA, from the
SideStore source) already has the switch, so it is all that's needed: install it and go
to step 4 under "Installing it". The separate phone-test workflow below is only for
testing a branch without publishing a release.

1. GitHub › Actions › **Studio phone-test IPA** › Run workflow, on the branch to test.
   It runs on a metered Mac runner, so run it once per round of testing.
2. When it finishes, download the **Spindle-Studio-PhoneTest** artifact (kept 14 days).
   It holds the `.ipa` and its SHA-256.
3. Its version is 1.0.0 and its build number is 100 plus the run number, so it is always
   newer than the earlier builds (Build IPA reached 74, the App Store build 24).

## Installing it

It has the same bundle ID as the current app (`com.micallb.spindle`), so in LiveContainer
it **replaces** Spindle.

1. **Make a backup first**: Settings › Your tapes › Back up to Files…, and keep it somewhere safe.
2. Extract the `.ipa` from the artifact zip.
3. Add it through SideStore or LiveContainer from Files, as usual.
4. Open Settings › Developer › Studio Testing.

## The switch

| Setting | What the app sees |
|---|---|
| Free | Not purchased. Studio items show the lock and offer the sheet. |
| Studio unlocked | Purchased. |
| Purchase pending | Unlock leads to "waiting for approval". Approve or Decline from the switch. |
| Store unavailable | The App Store has no product: the sheet says so and offers Try again. |
| Revoked (refund) | Was purchased, then refunded: everything behaves as Free. |
| Real StoreKit | Asks the App Store, which normally has no product for a sideloaded copy. |

Restore and Reset are on the same screen. Changes apply at once and survive relaunching.

## Test sequence

Do it in this order, and note anything that looks wrong with a screenshot.

1. **Free, first launch.** Nothing is locked that was free before: all twenty players, the
   five rooms, every free shell, label and lettering, 2D and 3D, backups, tips.
2. **Free, Studio items.** Each shows the Studio mark and opens the upgrade sheet once:
   - Settings › Look: Japanese Electronics, Record Shop, Your own room, Studio lighting,
     the four Studio crate materials.
   - Settings › Player: S-85, D-82, T-94.
   - Edit a tape: the four Studio shells, the Archive / Index / Meridian / Vector labels,
     the four Studio J-cards.
   - A tape's menu › Export: J-card PDF, Artwork, Reel loop video.
   - Settings › Spindle Studio › Listening journal.
   Not now closes the sheet and changes nothing.
3. **Unlock from the sheet** (switch on Free, tap Unlock). The choice that led to the
   sheet is made straight after, once. The sheet doesn't come back.
4. **Unlocked.** Try each item properly:
   - Rooms: both curated rooms in portrait and landscape, folded and unfolded on the Duo.
   - Your own room: import a photo, frame it for each screen, tone, light, duplicate, delete.
   - Lighting: the sliders and presets; the 3D stage changes, 2D doesn't (as the screen says).
   - Crates: each material on the shelf and crate, in 2D and 3D.
   - Players: each Studio deck plays, pauses, ejects (T-94: the latch), shows its meters
     (D-82: VU needles move; its LEVEL knob is printed art).
   - Cassettes: each shell in 2D and 3D (the window stays clear, reels show through);
     each label with a long title, an empty artist and another lettering; each J-card in
     the case, on the 3D card and on the opened insert; spines in the rack.
   - Exports: print the J-card PDF at 100% and measure the 50 mm bar and the 12.7 mm spine;
     fold it into a real case. Export each PNG. Make a 5 s and a 10 s video, and cancel one
     halfway: the share sheet shouldn't appear and nothing should be left behind.
   - Journal: play a tape for a minute, open the journal, then clear it.
5. **Pending.** Switch to Free, then Pending; tap Unlock: "waiting for approval". Approve
   from the switch: Studio unlocks without reopening anything. Repeat with Decline: stays
   free.
6. **Unavailable.** The sheet says Studio isn't available and offers Try again; nothing
   crashes and nothing free is locked.
7. **Revoked.** With Studio choices in use (a Studio room, player, crate, a tape with a
   Studio shell, label and J-card), switch to Revoked:
   - The room, player and crate fall back to the standard ones on screen.
   - Tapes already dressed keep their Studio look.
   - Choosing a Studio look again offers the sheet.
   - Switch back to Unlocked: the saved room, player and crate come back as they were.
8. **Restore and Reset.** Restore after Reset reports nothing to restore; after Unlocked,
   it reports restored.
9. **Backups.** Make a backup with Studio looks in it, reset the switch, restore the
   backup: the tapes keep their looks, and personal rooms come back.
10. **Relaunch** after each step that changes state: the state is kept.

## Checklist

- [ ] Nothing that was free is locked, in any state
- [ ] Every Studio item shows the mark while locked, and opens the sheet once
- [ ] Unlocking from the sheet makes the choice that led there, once
- [ ] Pending, approve and decline behave
- [ ] Unavailable shows the message and Try again
- [ ] Revoke: rooms, players, crates fall back; dressed tapes keep their look; nothing deleted
- [ ] Studio comes back with the saved choices
- [ ] J-card PDF prints at real size (50 mm bar, 12.7 mm spine) and folds into a case
- [ ] PNGs and loop video export and share; cancelling leaves nothing behind
- [ ] Journal counts only real playback and clears
- [ ] Backup and restore keep Studio looks and personal rooms
- [ ] Afterwards: reinstall the normal build and restore your own backup
