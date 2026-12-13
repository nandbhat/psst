# psst

A local-only clipboard manager for macOS. Arrange text, links, images and file references in the order you need. Paste compatible clips together or step through a stack one item at a time. History stays in memory by default.

[MIT license](LICENSE) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md)

![Clipboard panel with library tabs and color-coded preview cards](Docs/psst-dark.png)

Card colors come from the source app’s icon. If the icon is missing, neutral or multicolored with no dominant hue, psst uses the clip type. Use the tabs to switch collections, or start typing to search.

## Run

On macOS 13 or later with Swift 5.9 or newer and Apple Command Line Tools, run

```sh
./build-app.sh
open .build/psst.app
```

Copy text after launch. Click the clipboard icon in the menu bar to see up to ten recent clips. Choose a preview to copy the original clip again. Use ⌘V in the destination app. The menu also lets you pause capture, clear history or quit.

## Clipboard panel

Press ⇧⌘V or choose Open History in the menu. The panel appears at the bottom of the display under the pointer. Its cards show a snapshot of the history when opened. The app label is estimated from the frontmost app at capture time and can be wrong if you switch quickly.

- Scroll horizontally, click a card or use ← and → to select.
- Press Return or click **Paste** to paste the selection. Without Accessibility access, the button reads **Copy**. Double-click a card to paste that card alone. Drag a card into an app that accepts its format to copy it there.
- Escape or ⇧⌘V dismisses the panel without copying.
- If another app owns the shortcut, Open History remains available in the menu.

## Pinboards, favorites and snippets

![Sample library cards with a saved sign-off, a favorite email and a named company clip](Docs/library.png)

Use the tabs or the **+** menu in the panel header to open Favorites, Snippets or any pinboard. The menu includes all boards when space is limited. Search matches clip names and contents in the current view. Ordered selections stay intact when you switch views.

- Hover over a card or focus it with the arrow keys. Open its **…** menu to rename it, add it to Favorites or toggle its membership in one or more pinboards. ⌘D toggles the focused favorite. Renaming changes the label only. Leave the name empty to reset it.
- Choose **New Pinboard** in the **+** menu or **Pin to New Board** on a card. Open a board to rename or delete it. Deleting a board removes its memberships. Clips that lose their last pin immediately become subject to normal history limits and expiry.
- Press **⌘N** in the panel for a new plain-text snippet. Use the card menu to save a separate snippet from a text clip or edit an existing snippet. Press **⌘Return** to save or Escape to cancel. A saved copy is independent of the original, including when you later exclude its source app.
- Favorites, snippets and clips on any board are pinned. Renaming alone does not pin a clip. **Clear Unpinned History** leaves pins and board names intact. **Clear History Including Pins** asks for confirmation before removing everything, including empty boards and stack undo.
- **Memory-only mode applies to pins too.** Enable Save history on this Mac under Privacy & Retention to keep them after quit. Pinning never turns on disk storage automatically.

## Images, screenshots and files

![Image, Finder and text cards in light and dark mode](Docs/media.png)

- Copy a PNG, JPEG or TIFF image, or use ⌃⇧⌘4 to capture a region to the clipboard. Saving a screenshot to disk alone does not add it to history. Image clips keep the original image bytes.
- Copy files or folders in Finder. Each copy becomes a single card holding the local file URLs in order. A copied image file is a file reference. Moving, deleting or unmounting the original can make a reference unavailable. Deleting a card leaves the original untouched.
- Choose **… → Quick Look** in the panel header or press **⌘Y** to inspect the focused card. Files open in an embedded macOS Quick Look view. Use the file arrows for a grouped Finder copy. Images use an in-memory preview, and text and links show their local text. Press Escape to return to the cards.
- Choose **… → Type** to narrow results to text, rich text, links, images or files and folders. Combine it with the app filter and search. File cards match names. Image cards show dimensions.
- **Paste All** combines file-only clips into one Finder selection or text-based clips into a string. Multiple image clips and mixed media require **Start Stack**. Each stack step preserves the original format. A missing file leaves its entry in the stack for retry or Skip.
- Dragging a card offers that clip, including every reference in a grouped file card, as a copy. The destination decides which formats it accepts.

## Rich text and links

![Sample link and rich text cards in light and dark mode](Docs/formats.png)

Press **Return** to paste one clip with its original RTF, HTML or web address when available. The receiving app chooses which format it accepts. Double-click, quick paste, menu copies and individual Paste Stack items preserve those formats too. **Shift+Return** sends only the plain text. Paste All combines multiple text clips as plain text with the selected separator.

psst recognizes HTTP and HTTPS links and searches both the display text and the URL. Cards show text and the address when they differ. psst never renders HTML or downloads previews. A receiving app may load remote content when it accepts HTML. Shift+Return strips that markup from the outgoing clipboard without altering the saved clip.

## Find and quick paste

Open ⇧⌘V and start typing, or press ⌘F to select the search field. Search runs locally across the full text of each clip, including text beyond the card preview. Choose **… → Source app** to narrow the matches. Unknown app lists clips without an app label. Active filters appear next to Search. Choose **Clear filters** inside that menu to keep your search text.

- While editing the query, press ↓ or Tab to return to the cards. Use ← and → to move between matches and Space to mark a card. Escape in the search field clears both filters and returns to the cards.
- Press ⌘1 through ⌘9 to paste just the corresponding result. The shortcut labels at the bottom of the first nine cards follow the filtered results. Without Accessibility permission, quick paste copies the result for manual pasting.
- The numbered badges at the top of the cards show your separate paste order. Filtering keeps marked clips in the order list even when hidden. Return pastes that list if any cards are marked. Otherwise it pastes the focused match.
- Filters reset when you reopen the panel.

## Choose the paste order

![Three numbered clips in a custom paste order](Docs/order.png)

Hover over each card and click **+** in the order you want. You can also ⌘-click, or navigate with ← and → and press Space to toggle each card. Numbered badges show the paste order. The outline shows keyboard focus. Moving focus leaves the numbers intact.

- Shift-click to add a range in either direction from the last toggled card, or from the cursor if there is no anchor. Already numbered cards keep their positions.
- Toggle a numbered card off to close the gap. Toggle it on again to append it.
- Click a card without modifiers to return to single selection. Click the selected count to remove all badges without deleting history. Closing the panel resets the selection.

The **Paste order** list appears beside the cards when you mark a clip. Drag rows to reorder them. Click a row or use ↑ and ↓ to focus it, then press ⌥↑ or ⌥↓ to move it. Reverse flips the entire list. Delete or the × button removes an item from the selection. These actions leave clipboard history intact.

## Paste All

Mark two or more clips to see a scrollable preview. Reordering the list or changing the separator updates the preview. Press Return or click **Paste All** to insert the combined text. Without Accessibility access, **Copy All** places the same text on the clipboard for manual pasting.

The separator goes between clips only. Choose Newline, Space, Tab, Comma, None or Custom. Comma inserts a single comma. For a comma followed by a space, choose Custom and type `, `. Custom text is literal. Escape leaves the text field so you can use the panel shortcuts again. Reopening the panel resets the separator to Newline.

For example, select company, email, then name. Press ⌥↑ to move name above email. Choose Tab and press Return to paste company, name and email as a tab-separated row.

## Paste Stack

Start with either workflow.

- **From history** — Open ⇧⌘V, mark clips and arrange them in paste order. The **Start Stack** button appears when you mark the first clip. Click it or press ⇧⌘C. Each clip stays separate regardless of the Paste All separator.
- **From new copies** — Press ⇧⌘C with no clips marked, or choose Collect Paste Stack from the menu. Copy items in the order you need them. Repeats count separately. The first paste or Copy Next stops collection.

The floating panel lists the remaining clips in order and highlights the next one. Wait for the first item to appear. With direct paste enabled and the shortcut available, press ⌘V or click Paste Next once per item. For example, copy a name and an email, focus the name field, then press ⌘V, Tab, ⌘V. In manual mode click Copy Next for each item, then use ordinary ⌘V in the destination. Copy Next advances immediately.

### Manage a running stack

- Drag a row to change the order. Repeated copies have separate rows.
- Double-click the text in any row or click its action button to paste that item out of turn. In manual mode this copies the item. The rest stay in order.
- Skip removes the next row without changing the clipboard.
- Paste All sends the remaining rows together. Copy All does the same for manual pasting. Stacks from history use the separator chosen in the preview. Stacks collected from new copies use newlines.
- Undo restores the queue before the last move, skip, paste or manual copy. It leaves the clipboard and destination document alone. Copies collected after a move or skip are preserved. Undo does not restart collection after delivery.

When the last row leaves the stack, the panel closes. Choose **Undo Last Stack Change** from the psst menu to restore it. psst keeps one undo snapshot in memory until you undo, start a new stack, cancel, clear history or quit.

Press ⇧⌘C again or click × to cancel. Completion and cancellation release the temporary ⌘V shortcut and leave the system clipboard as it is. Opening history temporarily suspends the shortcut. Copying a menu preview switches a running stack to manual mode. Clear History cancels the stack and discards its undo snapshot.

Automatic mode advances when psst sends the paste keystroke. An app can ignore it or read the clipboard late. Check the destination before advancing quickly.

## Direct paste

To enable direct paste, choose **Open Accessibility Settings for Direct Paste…** from the psst menu. In System Settings → Privacy & Security → Accessibility, add psst if needed and turn it on. Local builds are ad hoc signed, so macOS may require approval again after a rebuild.

Without access, psst copies the selected content, closes the panel and shows a reminder to press ⌘V. Menu bar previews always copy only.

With access, psst places the selection on the system clipboard, closes the panel and sends ⌘V to the app that was in front when the panel opened. It skips the shortcut if another app is in front or the clipboard has changed. It cannot confirm which field is focused within that app or whether the app accepted the shortcut. The selected content stays on the clipboard. Using the panel preserves clip order and timestamps.

## Privacy and retention

Choose **Privacy & Retention…** in the menu bar, make changes and click **Apply**. The default is memory-only history with up to 100 unpinned clips, 25 MiB of clipboard content and no automatic expiry. Preferences, including excluded app names and bundle identifiers, persist separately from clipboard contents.

- Choose 10–500 unpinned clips and 1–100 MiB. Pinned clips count toward the shared byte limit. If they fill it, psst skips new copies until space is available. The byte limit includes UTF-8 text, URLs, RTF, HTML, image data and file references. Referenced file contents are never stored by psst. It excludes metadata, database overhead and the separate stack. Identical words with different formats are separate clips. A single copy larger than the limit is ignored.
- For unpinned clips, set expiration to 15 minutes, 1 hour, 1 day, 7 days or 30 days. Age starts at the latest copy. Expiration runs even while capture is paused. If psst is closed, saved clips are checked on next launch.
- **Choose Applications…** excludes apps by bundle identifier. Applying purges their attributed clips. psst checks the frontmost app before reading text. Fast app changes and unidentifiable sources can defeat attribution. Pause capture before copying sensitive text.
- Choose Delete from History in the … menu or press ⌘⌫ on a focused card to delete a clip, including its pins. Delete alone removes it from the ordered selection. Deleted, excluded and expired clips also leave search, previews, the running stack and its undo snapshot. Both history clearing actions also clear the stack. The macOS clipboard stays unchanged.

**Save history on this Mac** is optional. Enabling it saves current and future clips to `~/Library/Application Support/psst/history.sqlite`. The file is readable and writable by the owner and is **not encrypted by psst**. Backups and other software running under your account may access the file. Switching the setting off and applying removes the database while keeping current clips in memory. If a storage error appears, disk history may be stale. Check folder access before retrying. Removing the database does not erase backup copies.

## Limitations

psst checks the clipboard every 400 ms when idle. While collecting a stack and for 1.5 seconds after each captured copy, it checks every 50 ms. Opening history checks immediately. Copies overwritten between checks can still be missed. For a rapid sequence, start collecting with ⇧⌘C before the first copy. Grouped copies must consist entirely of file URLs. Other multi-item copies are skipped. HTML alone requires a plain text version, HTTP(S) address or readable RTF.

psst ignores standard concealed, transient and autogenerated markers. Unmarked sensitive text can still appear in the menu. Pause before copying secrets. psst has no network or cloud features. macOS Universal Clipboard operates independently.

## Checks

Run `swift run HistoryChecks` for format round trips, simulated paste delivery, stack controls, library changes, search and retention checks. Storage checks use a temporary database in `.build` and synthetic text. Run `swift run HistoryChecks --integration` in a graphical macOS session with pasteboard access to also check a private pasteboard. Neither uses the system clipboard.
