# Contributing to psst

psst is a native macOS clipboard manager. Keep clipboard processing local, preserve memory-only operation and use synthetic text in tests and screenshots.

## Build and test

Use macOS 13 or newer with Apple Command Line Tools and Swift 5.9 or newer. From the project root run

```sh
swift run HistoryChecks
./build-app.sh -c release
open .build/psst.app
```

The build script generates the app icon, includes the MIT license and signs the bundle locally. The app is ad hoc signed. A rebuild may require renewed Accessibility approval.

The test runner is a Swift executable so it also works with Command Line Tools installations without XCTest. Run `swift run HistoryChecks --integration` in a graphical session for private pasteboard coverage. The checks use synthetic content. Launching the app itself starts monitoring the system clipboard.

## Measuring the essentials

Run `swift run -c release HistoryChecks --benchmark` for median and 95th percentile timings over 100 iterations with synthetic clips. This isolates search, selection and capture logic. It excludes the system clipboard, polling delay, rendering and delivery to another app.

Run `./profile.sh` for an optimized, offscreen measurement of the history panel with 100 synthetic text clips. It builds a separate executable, leaves your clipboard alone and takes about a minute plus compilation. Run several times to see first-layout variation.

- The first sample and 30 warm samples time selection setup through synchronous layout at a simulated 1440 × 900 display size. They exclude shortcut dispatch, panel creation, app icon lookup, drawing and display presentation.
- After closing the panel, the tool samples process CPU over 60 seconds and reports the final physical footprint in decimal MB. It polls an in-memory clipboard at the normal idle interval. This excludes system pasteboard calls, global shortcuts and menu bar services.

Use `./profile.sh --first` to stop after one layout. Add `--images` to replace the six newest clips with synthetic 2560 × 1440 PNGs. Image creation happens before timing. First layout ends when the card frames are ready, before asynchronous previews finish. The quick run closes the panel immediately, so its memory reading excludes most thumbnail work. For a visual check, open a row of large images, search and clear the query rapidly, then dismiss and reopen. Check that each preview belongs to the right clip and that Return works even while previews load.

For the [roadmap targets](ROADMAP.md), record the Mac model, OS and build. Measure the first opening separately from repeated openings. Use a timed screen recording for shortcut to first usable frame and typing to updated results. Check idle CPU and memory over a minute in Activity Monitor with the panel closed and 100 text clips in memory. When testing capture latency, time from a synthetic clipboard write to its appearance in history before invoking any command that forces a poll.

## Project map

- `Sources/ClipboardCore` contains history, storage, selection, search and stack behavior.
- `Sources/psst` contains the menu, shortcut registration, macOS panels and paste delivery.
- `Tests/ClipboardCoreTests` contains the executable checks. Call new checks from the entry point in `HistoryTests.swift`.
- `Tools/Icon.swift` generates the app icon with Core Graphics and ImageIO.

## Changes

Start from a branch off main. Keep changes focused and describe the user-visible behavior and verification in your pull request. Add regression checks for new behavior. Include the macOS version and input method when reporting a UI bug. Use only made-up clips in examples. Never attach a real clipboard database or unredacted logs.

Contributions are distributed under the [MIT license](LICENSE).

## Manual checks for panel changes

1. Copy a fictional name, company and email. Open ⇧⌘V. Select cards with the plus buttons in a different order. Verify the badges, order list and combined preview agree.
2. Search for a single result. Combine source and type filters, then clear them from the header’s … menu. Verify the query and marked order survive. Check that Return uses the ordered selection and ⌘1 uses only that result. Repeat with Accessibility disabled and verify manual copy.
3. Copy formatted text from TextEdit and an HTTP link from a browser. Check Return, Shift+Return, individual stack items and plain-text Paste All in a rich-text document.
4. Drag a row, reverse the list and start a stack. Paste into a disposable form with ⌘V and Tab. Check focus, repeated values, skip, undo, cancel and the next ordinary paste.
5. Test light and dark appearances, a narrow window, a second display and a full-screen app. Check keyboard navigation, VoiceOver labels and shortcut conflicts.
6. With a disposable macOS account, test expiry, app exclusions, relaunch, clearing and switching off local storage. Do not erase personal history for a test.

### Selection and stack feedback

Mark and unmark a clip, reverse a selection and move rows with ⌥↑ and ⌥↓. Verify the numbers and preview follow the order. Repeat with Reduce Motion enabled. Collect more than five entries including two identical copies, scroll to the end, then advance. Check that the new Next row comes into view and the count drops once. Move the stack to the bottom of a display and verify that manual paste reminders remain visible. Retry a failed paste and check that the old error disappears.

### Media checks

Use disposable local files. Copy a screenshot to the clipboard, then copy a file and folder together in Finder. Check type filtering, ⌘Y, paging through grouped files and dragging to compatible destinations. Confirm that dragging leaves the originals in place. Move a source file and check that an attempted paste keeps the stack entry. Select a screenshot, text and a file, verify that Paste All is disabled, then step through the stack in a document that accepts all three.

### Library checks

Use synthetic clips. Pin a clip on two boards and mark it as a favorite. Rename it, filter by its label, move between boards and verify that Return pastes the unchanged text. Save a multiline snippet, edit it and check that Escape discards a draft. Test both memory-only and opt-in storage, including empty boards after relaunch. In a disposable account verify that clearing unpinned history preserves saved items, and that clearing including pins removes everything.
