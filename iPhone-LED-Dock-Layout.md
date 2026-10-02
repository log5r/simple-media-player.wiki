# iPhone LED dock layout

Design source: the supplied working-tree document `docs/iphone-layout.md` (not yet published in the main repository). Implementation and verification: October 3, 2026, using Xcode 27 and Swift 6. The implementation is currently in the working tree, awaiting a main-repository commit.

## Routing and shared behavior

`MainView` uses the phone shell for the iOS phone idiom. iPad and macOS continue to use the existing split navigation and bottom panel. Library, Playlists, Videos, and Search each have a navigation stack. Album, artist, and genre browsing drill down to track lists.

The iOS app build settings generate `UILaunchScreen`. Generated Info.plist inspection and simulator screenshots confirmed native full-screen sizing without compatibility-mode bars.

The phone shell uses `tabViewBottomAccessory` for a dock while `player.currentItem` exists. The dock opens a full-screen deck. The four deck pages are Display, Lyrics, Info, and Up Next. Up Next displays the existing playback queue and permits choosing a track; it does not create a second queue or support queue reordering. Landscape keeps this scrollable phone layout; a separate landscape design remains open.

Playback, library mutations, playlist persistence, metadata editing, lyrics editing, transformed export, AAC creation, and search filters reuse existing model and service paths. Library navigation does not replace the playback queue. Deleting a library track removes it from the playback queue and clears the current item when necessary.

LED colors and glass settings remain independent of the system appearance. The faceplate and controls use `BottomPanelPalette`. `VolumeSlotView` supports both orientations; desktop callers keep the vertical default. Phone lamps open a form containing key, speed, EQ, preamp, reverb, and presets. Video uses the existing player layer and full-screen video presentation with key and speed disabled. Output selection uses `AVRoutePickerView`.

## Presentation and lifecycle lessons

The `usesPhoneLayout` environment value must be applied **outside all sheet modifiers** at the root. Applying it only to the underlying phone content does not configure sheets presented by a parent modifier. A regression test reproduced the naming dialog's Export button outside the phone screen; moving the environment modifier after all sheets fixes the dialog.

Use `contentShape(Rectangle())` inside plain row-button labels containing a spacer. On Pro Max, a centered tap landed in blank space and did not start playback; the same test passed on the narrower 17e because its center coincided with the label. The library and Up Next now make the full row tappable.

Place accessibility identifiers on individual page buttons. An identifier on their outer stack can replace the identifiers exposed for every descendant button. UI tests reproduced this after replacing the segmented picker with 44-point page buttons.

Export preparation snapshots the requested items and prevents duplicate export preparation. On iOS, a single enum-backed sheet route presents either the missing-title dialog or the native share sheet. The captured plan and edited names start file copying only after the naming sheet dismisses; independent sheet modifiers failed to present the share sheet reliably. Exports use a unique temporary directory. File enumeration and temporary-directory cleanup run outside MainActor. The share controller's completion and dismantling both clean up its own directory. Partial export errors are shown after the share sheet closes, avoiding simultaneous alert and sheet presentation.

The multiple-edit action uses a bottom safe-area inset. A navigation toolbar with `.bottomBar` was hidden behind the containing tab bar; the inset keeps the action above the dock and tab bar. Native share actions such as Copy are accessibility cells, not buttons, and available actions differ by device. Tests should verify the native sheet, dismissal, and subsequent export availability rather than a specific activity.

The adjustment sheet hands a save request to the deck only after dismissal. AAC results invoked from the deck are presented inside the deck. Information loading retains the existing item/request validation. Timed lyrics are parsed when the raw lyrics change and use stable line indices for highlighting and scrolling; clock ticks do not reparse the entire document.

## Verification

The UI fixture is guarded by `DEBUG && os(iOS)` and the explicit `--ui-testing-phone-layout` launch argument. It inserts local WAV files and a playlist into an in-memory model container. It does not affect production data.

- Phone display tests exercise the library, dock, deck, adjustment sheet, lyrics, information, and Up Next, and assert 44-point transport/lamp targets and screen containment.
- Workflow tests exercise settings visibility, multiple selection and the metadata editor, playlist creation/add/rename/remove, and export naming followed by the native share sheet.
- iPad smoke tests verify the split layout, desktop controls, and settings.
- macOS checks cover localized main-screen/settings interactions, sidebar focus, localization unit tests, and marquee hit testing.
- Strict lint is run on every changed Swift file. The baseline is not expanded. Whole-repository normal lint also runs; unrelated existing warnings remain.

Verified on October 3, 2026:

- iPhone 17e (iOS 27): all four appearance/LED-style deck tests passed. The final English/dark regression rerun also passed with the full-row touch fix and Up Next selection check. Playlist create/add/rename/remove and settings/multiple editing passed in targeted runs.
- iPad Pro 11-inch M5 (iOS 27): main screen and settings smoke test passed.
- macOS 27: application build, localization unit tests, marquee hit-testing regression test, and two main-screen/settings/sidebar UI tests passed.
- Normal repository lint passed with existing unrelated warnings. Strict lint on all 31 changed Swift files passed with no new violations; `git diff --check` passed.

iPhone 17 Pro Max (iOS 27): English/dark and Japanese/light/backlit deck tests passed, including center-of-row taps and Up Next track changes. Export naming, native share-sheet presentation and dismissal, and availability of a subsequent export also passed.

The final phone test commands exited successfully. Xcode result collection stalled in child `simctl diagnose` processes after the test suites had passed; terminating only those diagnostic collectors allowed both result bundles to finalize with exit code 0. Test runners and apps were not interrupted. The optional diagnostic archives are incomplete.

Manual checks still needed: physical-device VoiceOver speech and AirPlay routing, video full-screen playback on hardware, very large Dynamic Type sizes, and interactive playlist drag reordering. The automated fixtures contain audio only.
