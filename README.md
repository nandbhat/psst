# psst

A local-only clipboard manager for macOS. Arrange text, links, images and file references in the order you need. Paste compatible clips together or step through a stack one item at a time. New installations keep clips in memory unless you choose encrypted local history.

[MIT license](LICENSE) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md)

## Download for Mac

**[Download psst 0.2.0 Beta 2 for Apple silicon](https://github.com/nandbhat/psst/releases/download/v0.2.0-beta.2/psst-0.2.0-beta.2-arm64.dmg)** · macOS 13 or later · [Release notes and checksum](https://github.com/nandbhat/psst/releases/tag/v0.2.0-beta.2)

Quit any older copy, open the DMG and drag **psst** into **Applications**. Eject the disk image and launch psst from Applications. Look for the menu bar icon.

This beta is ad hoc signed. It has no Apple Developer ID signature or notarization. macOS may block the first launch. Only if you trust the download and have verified its integrity, follow [Apple’s guidance for opening an unverified app](https://support.apple.com/en-us/102445). Leave Gatekeeper enabled.

Card colors come from the source app’s icon. If the icon is missing, neutral or multicolored with no dominant hue, psst uses the clip type. Use the tabs to switch collections, or start typing to search.

## Build from source

On macOS 13 or later with Swift 5.9 or newer and Apple Command Line Tools, run

```sh
./build-app.sh
open .build/psst.app
```

On a fresh installation, choose whether to save encrypted history and click **Get Started** to begin capture. Direct Paste is optional. macOS asks you to approve access in Privacy & Security; this can control apps and monitor your keyboard. You can skip it and paste manually.

By default, ./build-app.sh signs ad hoc for local use, so rebuilding may require reapproval. For distribution, set PSST_SIGN_IDENTITY to a stable Developer ID Application identity when running the script. It signs with hardened runtime and a timestamp; notarize and staple the distribution separately, and test a fresh install and update. Signing does not grant permissions automatically.

Copy text after launch. Click the clipboard icon in the menu bar to see up to ten recent clips. Choose a preview to copy the original clip again. Use ⌘V in the destination app. The menu also lets you pause capture, clear history or quit.

## Clipboard panel

Press ⇧⌘V or choose Open History in the menu. The panel appears at the bottom of the display under the pointer. Its cards show a snapshot of the history when opened. The app label is estimated from the frontmost app at capture time and can be wrong if you switch quickly.

- Scroll horizontally, click a card or use ← and → to select.
- Press Return or click **Paste** to paste the selection. Without Accessibility access, the button reads **Copy**. Double-click a card to paste that card alone. Drag a card into an app that accepts its format to copy it there.
- Escape closes a preview, clears a search, then dismisses the panel. ⇧⌘V closes it immediately.
- If another app owns the shortcut, Open History remains available in the menu.

## Pinboards, favorites and snippets

Use the tabs or the **+** menu in the panel header to open Favorites, Snippets or any pinboard. The menu includes all boards when space is limited. Search matches clip names and contents in the current view. Ordered selections stay intact when you switch views.

- Hover over a card or focus it with the arrow keys. Open its **…** menu to rename it, add it to Favorites or toggle its membership in one or more pinboards. ⌘D toggles the focused favorite. Renaming changes the label only. Leave the name empty to reset it.
- Choose **New Pinboard** in the **+** menu or **Pin to New Board** on a card. Open a board to rename or delete it. Deleting a board removes its memberships. Clips that lose their last pin immediately become subject to normal history limits and expiry.
- Press **⌘N** in the panel for a new plain-text snippet. Use the card menu to save a separate snippet from a text clip or edit an existing snippet. Press **⌘Return** to save or Escape to cancel. A saved copy is independent of the original, including when you later exclude its source app.
- Favorites, snippets and clips on any board are pinned. Renaming alone does not pin a clip. **Clear Unpinned History** leaves pins and board names intact. **Clear History Including Pins** asks for confirmation before removing everything, including empty boards and stack undo.
- **Memory-only mode applies to pins too.** Enable **Save encrypted history on this Mac** under History & Privacy to keep them after quit. Pinning never turns on disk storage automatically.

## Images, screenshots and files

- Copy a PNG, JPEG or TIFF image, or use ⌃⇧⌘4 to capture a region to the clipboard. Saving a screenshot to disk alone does not add it to history. Image clips keep the original image bytes.
- Copy files or folders in Finder. Each copy becomes a single card holding the local file URLs in order. A copied image file is a file reference. Moving, deleting or unmounting the original can make a reference unavailable. Deleting a card leaves the original untouched.
- Cards for single image files show thumbnails as they come into view, before you select them. macOS may ask for folder access when you browse images in protected locations. If psst can't read a file, the card still shows its name.
- Choose **… → Quick Look** in the panel header or press **⌘Y** to inspect the focused card. Files open in an embedded macOS Quick Look view. Use the file arrows for a grouped Finder copy. Images use an in-memory preview, and text and links show their local text. Press Escape to return to the cards.
- Choose **… → Type** to narrow results to text, rich text, links, images or files and folders. Combine it with the app filter and search. File cards match names. Image cards show dimensions.
- **Paste All** combines file-only clips into one Finder selection or text-based clips into a string. Multiple image clips and mixed media require **Start Stack**. Each stack step preserves the original format. A missing file leaves its entry in the stack for retry or Skip.
- Dragging a card offers that clip, including every reference in a grouped file card, as a copy. The destination decides which formats it accepts.

## Rich text and links

Press **Return** to paste one clip with its original RTF, HTML or web address when available. The receiving app chooses which format it accepts. Double-click, quick paste, menu copies and individual Paste Stack items preserve those formats too. **Shift+Return** sends only the plain text. Paste All combines multiple text clips as plain text with the newline separator.

psst recognizes HTTP and HTTPS links and searches both the display text and the URL. Cards show text and the address when they differ. psst never renders HTML or downloads previews. A receiving app may load remote content when it accepts HTML. Shift+Return strips that markup from the outgoing clipboard without altering the saved clip.

## Find and quick paste

Open ⇧⌘V and start typing, or press ⌘F to select the search field. Search runs locally across the full text of each clip, including text beyond the card preview. Choose **… → Source app** to narrow the matches. Unknown app lists clips without an app label. Active filters appear next to Search. Choose **Clear filters** inside that menu to keep your search text.

- Tab switches between search and the cards. While typing, ↓ or ↑ moves to the next or previous match. Use ← and → on cards and Space to mark a card. With nothing marked, ↑ and ↓ also navigate results. Escape clears the query and preserves filters.
- Press ⌘1 through ⌘9 to paste just the corresponding result. The shortcut labels at the bottom of the first nine cards follow the filtered results. Without Accessibility permission, quick paste copies the result for manual pasting.
- Numbered badges at the bottom-right show the paste order. Filtering keeps marked clips selected even when they are hidden. Return pastes the marked selection if compatible; otherwise it pastes the focused match when nothing is marked.
- Filters reset when you reopen the panel.

## Choose the paste order

Hover over a card and click **+**, ⌘-click it, or use ← and → and press Space to mark it. Clips are numbered in the order you mark them; the number appears at the bottom-right of each card. The outline shows keyboard focus.

- Shift-click adds a range from the last toggled card, or from the cursor if there is no anchor.
- Toggle a numbered card off to remove it and close the gap. Toggle it on again to append it.
- Click a card without modifiers to return to a single selection. Closing the panel resets the selection.

The compact panel does not show an order list or combined preview. To change the order, unmark clips and mark them again in the desired order.

## Paste All

Mark two or more compatible clips, then press Return or click **Paste All**. Text-based clips are combined as plain text with newlines between them. A files-only selection is combined into one Finder selection. Multiple images and mixed types cannot be combined; use Start Stack to paste them one at a time.

Without Accessibility access, **Copy All** places the combined result on the clipboard for manual pasting.

## Paste Stack

Start with either workflow.

- **From history** — Open ⇧⌘V, mark clips and arrange them in paste order. After marking at least one clip, choose **Start Stack** from the **…** menu or press ⇧⌘C. Each clip stays separate regardless of the Paste All separator.
- **From new copies** — Press ⇧⌘C with no clips marked, or choose Collect Paste Stack from the menu. Copy items in the order you need them. Repeats count separately. The first paste or Copy Next stops collection.

The floating panel lists the remaining clips in order and highlights the next one. Wait for the first item to appear. With direct paste enabled and the shortcut available, press ⌘V or click Paste Next once per item. For example, copy a name and an email, focus the name field, then press ⌘V, Tab, ⌘V. In manual mode click Copy Next for each item, then use ordinary ⌘V in the destination. Copy Next advances immediately.

### Manage a running stack

- Drag a row to change the order. Repeated copies have separate rows.
- Double-click the text in any row or click its action button to paste that item out of turn. In manual mode this copies the item. The rest stay in order.
- Skip removes the next row without changing the clipboard.
- Paste All sends the remaining rows together. Copy All does the same for manual pasting. For text rows, Paste All uses newlines.
- Undo restores the queue before the last move, skip, paste or manual copy. It leaves the clipboard and destination document alone. Copies collected after a move or skip are preserved. Undo does not restart collection after delivery.

When the last row leaves the stack, the panel closes. Choose **Undo Last Stack Change** from the psst menu to restore it. psst keeps one undo snapshot in memory until you undo, start a new stack, cancel, clear history or quit.

Press ⇧⌘C again or click × to cancel. Completion and cancellation release the temporary ⌘V shortcut and leave the system clipboard as it is. Opening history temporarily suspends the shortcut. Copying a menu preview switches a running stack to manual mode. Clear History cancels the stack and discards its undo snapshot.

Automatic mode advances when psst sends the paste keystroke. An app can ignore it or read the clipboard late. Check the destination before advancing quickly.

## Direct paste

To enable direct paste, choose **Open Accessibility Settings for Direct Paste…** from the psst menu. In System Settings → Privacy & Security → Accessibility, add psst if needed and turn it on. Local builds are ad hoc signed, so macOS may require approval again after a rebuild. If the switch remains on but direct paste is unavailable after a rebuild, quit psst, remove its stale Accessibility entry, add the current `.build/psst.app`, enable it, and restart psst.

Without access, psst copies the selected content, closes the panel and shows a reminder to press ⌘V. Menu bar previews always copy only.

With access, psst places the selection on the system clipboard, closes the panel and sends ⌘V to the app that was in front when the panel opened. It checks the clipboard revision and frontmost app again before sending. When the target exposes a focused Accessibility element or window, psst also checks that it still matches. A focus change falls back to manual paste. Some apps expose only the window or process. psst cannot confirm that the recipient accepted the shortcut. The selected content stays on the clipboard. Using the panel preserves clip order and timestamps.

## Privacy and retention

Choose **History & Privacy…** in the menu bar, make changes and click **Apply changes**. The default limits allow up to 100 unpinned clips, 25 MiB of clipboard content and no automatic expiry. Preferences, including excluded app names and bundle identifiers, persist separately from clipboard contents.

- Choose 10–500 unpinned clips and 1–100 MiB. Pinned clips count toward the shared byte limit. If they fill it, psst skips new copies until space is available. The byte limit includes UTF-8 text, URLs, RTF, HTML, image data and file references. Referenced file contents are never stored by psst. It excludes metadata, database overhead and the separate stack. Identical words with different formats are separate clips. If a clip exceeds the limit, pins leave too little space or a selection has an unsupported format, a brief notice explains the skip without displaying the clip.
- For unpinned clips, set expiration to 15 minutes, 1 hour, 1 day, 7 days or 30 days. Age starts at the latest copy. Expiration runs even while capture is paused. If psst is closed, saved clips are checked on next launch.
- **Choose Applications…** excludes apps by bundle identifier. Applying purges their attributed clips. psst checks the frontmost app before reading text. Fast app changes and unidentifiable sources can defeat attribution. Pause capture before copying sensitive text.
- Choose Delete from History in the … menu or press ⌘⌫ on a focused card to delete a clip, including its pins. Delete alone removes it from the ordered selection. Deleted, excluded and expired clips also leave search, previews, the running stack and its undo snapshot. Both history clearing actions also clear the stack. The macOS clipboard stays unchanged.

**Save encrypted history on this Mac** stores clips in `~/Library/Application Support/psst/history.sqlite`. psst uses CryptoKit AES-256-GCM for each clip and the board list. Clipboard data, file paths, source labels, timestamps, favorites and snippets are encrypted. SQLite structure, random record IDs, record counts and approximate sizes remain visible. The random key lives in the macOS login Keychain. Losing that key makes saved history unreadable. A locally signed update may prompt for Keychain access again.

Upgrading from Beta 1 keeps your saving preference. On first successful open, psst converts the old database in a single transaction. Quit older versions before upgrading and avoid reopening them after migration. An unavailable key or invalid record leaves the previous database in place, which means a failed migration can leave unencrypted history on disk. Check **History & Privacy**, unlock the Keychain and retry with saving enabled. Switching saving off after a successful open deletes the database and keeps current clips in memory. The Keychain item remains available for future use.

Encryption protects a copy of the saved data. Clips remain readable in the open app and in process memory. The macOS clipboard, original files, old backups and filesystem snapshots are outside this protection.

## Limitations

psst checks the clipboard every 75 ms when idle. While collecting a stack and for 1.5 seconds after each captured copy, it checks every 30 ms. Opening history checks immediately. Copies overwritten between checks can still be missed. For a rapid sequence, start collecting with ⇧⌘C before the first copy. Grouped copies must consist entirely of file URLs. Other multi-item copies are skipped. HTML alone requires a plain text version, HTTP(S) address or readable RTF.

psst ignores standard concealed, transient and autogenerated markers. Unmarked sensitive text can still appear in the menu. Pause before copying secrets. psst has no network or cloud features. macOS Universal Clipboard operates independently.

## Checks

Run `swift run HistoryChecks` for format round trips, simulated paste delivery, stack controls, library changes, search and retention checks. Storage checks use temporary databases in `.build`, synthetic content and ephemeral keys. They cover plaintext migration, rollback, tampering and denied key access. Run `swift run HistoryChecks --integration` in a graphical macOS session with pasteboard access to check a private pasteboard and insertion into an AppKit text view. Neither uses the system clipboard. Run `./profile.sh --check-flow` for offscreen search and keyboard checks.
