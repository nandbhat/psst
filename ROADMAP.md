# psst

An open-source, local-only clipboard manager for macOS. Pick clips in any order, see what comes next, then paste them together or one at a time.

## Current milestone · Make the essentials feel effortless

Freeze new features while we verify the everyday workflow. A change should make copying, finding, ordering or pasting easier, faster or more reliable. Keep the default path short and the app quiet when idle.

- [ ] Verify the ordered paste workflow below in real apps, including rapid input, focus changes and denied Accessibility access.
- [ ] Check that a single paste takes only ⇧⌘V and Return. Keep secondary controls out of the way. Make selection and renumbering easy to follow, including with Reduce Motion enabled.
- [ ] Measure a release build with 100 text clips. Target under 100 ms from shortcut to visible panel, 50 ms from keystroke to visible search results and 100 ms from copy to capture. Target idle CPU below 0.5% and memory below 50 MB. Keep network requests at zero.
- [ ] Prepare the open-source release after these checks. Revisit shortcut conflicts and launch at login based on everyday use. Defer compact mode and display preferences.

These are targets. Polling runs every 400 ms when idle and every 50 ms while collecting a stack or within 1.5 seconds of a captured copy. Opening history checks immediately. The first copy after idle can still exceed the latency target. Measure actual latency, missed copies and CPU use during bursts and at idle.

### Offscreen baseline

On macOS 27.0.1 arm64, five fresh [profile runs](CONTRIBUTING.md#measuring-the-essentials) gave first layouts of 155, 69, 55, 57 and 54 ms. Warm medians ranged from 23 to 25 ms. One 60-second idle sample averaged 0.020% CPU and ended at 21.3 MB physical footprint. These numbers describe the synthetic test process. The full app still needs a live desktop measurement, especially for first opening.

In a separate comparison on the same machine, moving image previews off the main thread reduced median first layout with six synthetic PNGs from 90.2 to 48.1 ms. Text-only medians were 47.0 and 47.2 ms. Each case used seven fresh processes per version, alternating build order. The measurement ends before previews finish loading. We skipped preparing a hidden panel at startup because it added about 8.5 MB before first use.

## The first workflow to test

Copy a name, an email address and a company. Open psst with ⇧⌘V. Select company, name and email, in that order. Each card shows its position. Move email to second place. Start a stack with ⇧⌘C. In a form, press ⌘V, Tab, ⌘V, Tab, ⌘V. The fields should contain company, email and name. The next ⌘V should behave normally.

Repeat with Paste All in a text editor. Expect the same three values on separate lines. Neither action should create duplicate history entries.

## Build order

Each checkbox is a separate piece of work. Checked items are implemented. Live macOS verification is tracked separately below.

### First release

- [x] 01 · Capture plain text. Run as a menu bar app. Keep the latest 100 distinct clips in memory. Recopying moves a clip to the front. Ignore empty, concealed and transient clipboard entries. Include pause, clear and quit.
- [x] 02 · Open history. Show a horizontal strip of cards at the bottom of the active display with ⇧⌘V. Show text, source app when available and copy time. Navigate with arrows, dismiss with Escape and return focus to the previous app.
- [x] 03 · Paste one clip. Return or double-click pastes at the previous cursor. With Accessibility access off, copy the item and explain how to paste manually. Ignore psst's own clipboard writes.
- [x] 04 · Choose the order. ⌘-click or a keyboard toggle adds a card to the end of the selection. Shift-click adds a range from anchor to target. Show numbered badges. Deselecting closes gaps. Reselecting appends. Keep selection independent of history sorting and search.
- [x] 05 · Review and reorder. Show the selection as a compact list. Drag rows or use keyboard controls to move items. Allow removal, reversal and clearing without deleting history.
- [x] 06 · Paste All options. Offer newline (default), space, tab, comma, no separator and custom text. Preview the result.
- [x] 07 · Paste Stack. ⇧⌘C starts a stack from the selection or starts collecting new copies in copy order. Preserve repeats in a stack. Show the next item and remaining count. Advance once per ⌘V while active. End on completion or cancellation. Provide an explicit next-item control when automatic advancement is unavailable.
- [x] 08 · Manage a running stack. Reorder remaining rows, paste a row out of turn, skip, undo the last stack change, paste the remainder or cancel. Undo restores queue state only. Clear History also clears the stack.
- [x] 09 · Find clips. Type to search locally, filter by source app and use ⌘1–9 for visible results while the panel is open.
- [x] 10 · Control retention. Add app exclusions, individual deletion, expiration and a storage limit before enabling optional on-disk history. Keep a memory-only option. Test deletion across search results, previews and storage.

### Next releases

- [x] 11 · Support rich text and links. Preserve formatting for single pastes and offer plain text with Shift. Never fetch link previews automatically.
- [x] 12 · Add images and file references, local Quick Look previews, type filters and drag-out. Support mixed stacks one item at a time. Disable unsupported Paste All combinations with an explanation.
- [x] 13 · Add named pinboards, favorites, renaming and editable text snippets. Show exactly what survives expiry and offer deletion including pins.

## Engineering and release checks

- Use Swift, AppKit for the panel and clipboard integration, and SwiftUI for cards and settings. Keep ordering logic independent of the UI. SQLite stores history when enabled.
- Test selection order, reverse ranges, duplicates, cancellation and empty stacks. Verify focus and rapid sequential pastes in TextEdit, a browser form and a code editor. Test denied permissions. A paste shortcut alone cannot prove the destination accepted a value.
- No account, cloud upload, sync service, analytics or network dependency. Document that macOS Universal Clipboard is controlled separately by the OS. Sensitive clipboard markers are best effort. Do not promise automatic detection of every secret.
- The [MIT license](LICENSE) covers the project. See [contributing](CONTRIBUTING.md) for the build, automated checks and manual macOS test plan.

## Reference workflows

[Paste on Mac](https://pasteapp.io/help/paste-on-mac) and [Paste Stack updates](https://pasteapp.io/updates) inform the interactions. Numbered selection rules and separator choices above are psst design decisions.
