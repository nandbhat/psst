import ImageIO
import UniformTypeIdentifiers
import AppKit
import Carbon
import ClipboardCore
import SwiftUI

@MainActor
private final class Selection: ObservableObject {
    @Published var draft: LibraryDraft?
    @Published var inspecting = false
    @Published var fileIndex = 0
    @Published var stackActive = false
    @Published var index = 0 { didSet { fileIndex = 0 } }
    @Published var showSelectionDetails = false
    @Published var search = HistorySearch([])
    weak var field: NSSearchField?

    func filter(_ clips: [Clip], query: String, source: HistorySearch.Source, kind: ClipKind? = nil, scope: LibraryScope? = nil) {
        keyboardAnchor = nil; keyboardLead = nil
        inspecting = false
        search = HistorySearch(clips, query: query, source: source, kind: kind, scope: scope ?? search.scope)
        index = search.results.first ?? 0
    }

    @Published var marked = OrderedSelection() { didSet { keyboardAnchor = nil; keyboardLead = nil } }
    var keyboardAnchor: UUID?
    var keyboardLead: UUID?
    @Published var separator = PasteSeparator.newline
    @Published var custom = ""

    func output(in clips: [Clip], plain: Bool = false) -> ClipContent? {
        guard clips.indices.contains(index),
              !marked.ids.isEmpty || search.results.contains(index) else { return nil }
        return marked.output(in: clips, cursor: clips[index].id,
                           separator: separator.value(custom: custom), plain: plain)
    }

    func clearMarks() {
        marked = OrderedSelection()
        if !search.results.contains(index) { index = search.results.first ?? 0 }
    }

    func focus(_ id: UUID, in clips: [Clip]) {
        if let target = clips.firstIndex(where: { $0.id == id }) { index = target }
    }

    func navigate(_ step: Int, moving: Bool, in clips: [Clip]) {
        guard !marked.ids.isEmpty, clips.indices.contains(index) else { return }
        let current = clips[index].id
        if moving {
            marked.move(current, by: step)
        } else if let row = marked.ids.firstIndex(of: current) {
            focus(marked.ids[PanelLayout.next(row, by: step, count: marked.ids.count)], in: clips)
        } else {
            focus(marked.ids[step > 0 ? 0 : marked.ids.count - 1], in: clips)
        }
    }

    func remove(_ id: UUID, in clips: [Clip]) {
        guard let row = marked.ids.firstIndex(of: id) else { return }
        marked.remove(id)
        if marked.ids.isEmpty { clearMarks() }
        else if clips[index].id == id {
            focus(marked.ids[min(row, marked.ids.count - 1)], in: clips)
        }
    }

    func click(_ target: Int, in clips: [Clip], flags: NSEvent.ModifierFlags) {
        if flags.contains(.shift) {
            marked.extend(to: clips[target].id, from: clips[index].id,
                          visible: search.results.map { clips[$0].id })
        } else if flags.contains(.command) {
            marked.toggle(clips[target].id)
        } else {
            marked = OrderedSelection()
        }
        index = target
        field?.window?.makeFirstResponder(nil)
    }
}

// A key nonactivating panel borrows keyboard focus without activating CocoPaste.
// AppKit gives focus back when the panel orders out.
final class HistoryPanel: NSPanel {
    private var selection = Selection()
    private var clips: [Clip] = []
    private var feedback: PasteNotice?
    private var onPaste: ((ClipContent) -> Bool)?
    weak var history: ClipboardHistory?
    var onEdit: ((Clip) -> Void)?
    var isEditing: Bool { selection.draft != nil }
    var onDelete: ((UUID) -> Void)?

    // Rebuild the snapshot and its indices together so a filtered row can never
    // point to the next clip after a removal.
    func purge(_ removed: [Clip]) {
        let ids = Set(removed.map(\.id))
        guard clips.contains(where: { ids.contains($0.id) }) else { return }
        reload(clips.filter { !ids.contains($0.id) }, preservingDraft: true)
    }

    private func reload(_ snapshot: [Clip], scope: LibraryScope? = nil, focus: UUID? = nil,
                        preservingDraft: Bool = false) {
        guard let host = contentView as? NSHostingView<HistoryStrip> else { return }
        let old = selection
        let focused = clips.indices.contains(old.index) ? clips[old.index].id : nil
        clips = snapshot
        let updated = Selection()
        let remaining = Set(snapshot.map(\.id))
        if preservingDraft, let draft = old.draft {
            if let source = draft.sourceID, !remaining.contains(source) {
                feedback = PasteNotice(message: "The original clip expired or was removed", anchor: frame)
            } else {
                updated.draft = draft
            }
        }
        updated.marked = old.marked
        for id in old.marked.ids where !remaining.contains(id) { updated.marked.remove(id) }
        updated.stackActive = old.stackActive
        updated.separator = old.separator
        updated.custom = old.custom
        if let scope {
            updated.filter(clips, query: "", source: .all, scope: scope)
        } else {
            updated.filter(clips, query: old.search.query, source: old.search.source,
                           kind: old.search.kind, scope: old.search.scope)
        }
        if let id = focus ?? focused, updated.search.results.contains(where: { clips[$0].id == id }) {
            updated.focus(id, in: clips)
        }
        selection = updated
        var view = host.rootView
        view.clips = clips
        view.boards = history?.boards ?? []
        view.selection = updated
        host.rootView = view
        view.resize(false, updated.draft != nil)
    }

    private func organize(_ action: LibraryAction) {
        guard let history else { return }
        var scope: LibraryScope?
        var focus: UUID?
        do {
            switch action {
            case .edit(let draft):
                selection.inspecting = false
                selection.draft = draft
                return
            case .cancel:
                selection.draft = nil
                return
            case .favorite(let clip):
                try history.organize(clip.id, favorite: !clip.details.favorite)
            case .membership(let id, let board):
                try history.organize(id, toggleBoard: board)
            case .save(let draft):
                let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                switch draft.mode {
                case .board(let old, let id):
                    try history.setBoard(old, name: name)
                    if let id { try history.organize(id, toggleBoard: name) }
                    scope = .board(name)
                case .deleteBoard(let name):
                    history.deleteBoard(name)
                    scope = .history
                case .rename(let id):
                    try history.organize(id, title: name)
                case .snippet(let id, let board):
                    let original = history.clips.first { $0.id == id }
                    focus = try history.saveSnippet(id: id, title: name, text: draft.text, board: board)
                    if let original, original.text != draft.text { onEdit?(original) }
                    scope = board.map(LibraryScope.board) ?? .snippets
                }
            }
            reload(history.clips, scope: scope, focus: focus)
        } catch {
            selection.draft?.error = (error as? LibraryError)?.rawValue ?? error.localizedDescription
        }
    }

    var onDismiss: (() -> Void)?
    var stackActive: Bool {
        get { selection.stackActive }
        set { selection.stackActive = newValue }
    }
    var stackSeparator: String { selection.separator.value(custom: selection.custom) }
    var stackContents: [ClipContent]? { selection.marked.orderedContent(in: clips) }
    override var canBecomeKey: Bool { true }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        isFloatingPanel = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        title = "CocoPaste Clipboard History"
    }

    func show(_ clips: [Clip], paused: Bool, canPaste: Bool, startStack: @escaping () -> Void, onPaste: @escaping (ClipContent) -> Bool) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main else { return }
        self.clips = clips
        self.onPaste = onPaste
        selection = Selection()
        selection.filter(clips, query: "", source: .all)
        selection.marked = OrderedSelection()
        selection.separator = .newline
        selection.custom = ""
        let frame = PanelLayout.frame(in: screen.visibleFrame)
        setFrame(frame, display: false)
        let view = HistoryStrip(clips: clips, boards: history?.boards ?? [],
                                persistent: history?.policy.persistent ?? false,
                                organize: { [weak self] action in self?.organize(action) },
                                paused: paused, selection: selection,
                                canPaste: canPaste, paste: { [weak self] in self?.pasteSelected() },
                                delete: { [weak self] id in self?.onDelete?(id) },
                                startStack: startStack, close: { [weak self] in self?.dismiss() },
                                resize: { [weak self] preview, inspecting in
                                    guard let self else { return }
                                    var compact = false
                                    if inspecting, self.selection.draft == nil, self.clips.indices.contains(self.selection.index) {
                                        let clip = self.clips[self.selection.index]
                                        compact = PanelLayout.isCompactInspection(text: clip.text, hasMedia: clip.image != nil || !(clip.files?.isEmpty ?? true))
                                    }
                                    let frame = PanelLayout.frame(in: screen.visibleFrame, preview: preview, inspecting: inspecting, compactInspection: compact)
                                    self.setFrame(frame, display: true)
                                })
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nil)
    }

    func dismiss() {
        feedback?.orderOut(nil)
        onPaste = nil
        orderOut(nil)
        contentView = nil
        clips.removeAll()
        selection.draft = nil
        selection.field = nil
        selection.search = HistorySearch([])
        selection.custom = ""
        onDismiss?()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible, onPaste != nil { dismiss() }
    }

    private func pasteSelected(plain: Bool = false) {
        guard let text = selection.output(in: clips, plain: plain) else {
            if selection.marked.ids.count > 1 {
                explain("Use Start Stack to paste mixed items or images one at a time")
            } else {
                explain("No matching clip to paste")
            }
            return
        }
        paste(text)
    }

    private func explain(_ message: String) {
        feedback?.orderOut(nil)
        feedback = PasteNotice(message: message, anchor: frame)
    }

    private func paste(_ text: ClipContent) {
        guard text.filesAvailable else { explain("Original file unavailable"); return }
        if onPaste?(text) == true { dismiss() }
        else { explain("Couldn’t copy to the clipboard. Try again.") }
    }

    private func escape() {
        if selection.inspecting {
            selection.inspecting = false
        } else if !selection.search.query.isEmpty {
            makeFirstResponder(nil)
            selection.filter(clips, query: "", source: selection.search.source, kind: selection.search.kind)
        } else {
            dismiss()
        }
    }

    private func moveResult(_ step: Int) {
        if let next = selection.search.navigate(from: selection.index, by: step) {
            selection.index = next
        }
    }

    private func handleShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
              (firstResponder as? NSTextView)?.hasMarkedText() != true else { return false }
        let key = Int(event.keyCode)
        if let draft = selection.draft {
            if key == kVK_Return { organize(.save(draft)); return true }
            guard let editor = firstResponder as? NSTextView else { return false }
            switch key {
            case kVK_ANSI_A: editor.selectAll(nil)
            case kVK_ANSI_X: editor.cut(nil)
            case kVK_ANSI_C: editor.copy(nil)
            case kVK_ANSI_V: editor.pasteAsPlainText(nil)
            case kVK_ANSI_Z: editor.undoManager?.undo()
            default: return false
            }
            return true
        }
        if key == kVK_ANSI_A, let editor = firstResponder as? NSTextView, selection.field?.currentEditor() === editor {
            editor.selectAll(nil)
            return true
        }
        if key == kVK_ANSI_N {
            let board: String?
            if case .board(let name) = selection.search.scope { board = name } else { board = nil }
            organize(.edit(LibraryDraft(.snippet(nil, board))))
            return true
        }
        if key == kVK_ANSI_D, selection.search.results.contains(selection.index) {
            organize(.favorite(clips[selection.index]))
            return true
        }
        if key == kVK_Delete || key == kVK_ForwardDelete {
            guard !(firstResponder is NSTextView) else { return false }
            if !event.isARepeat, selection.search.results.contains(selection.index) {
                onDelete?(clips[selection.index].id)
            }
            return true
        }
        if key == kVK_ANSI_Y {
            if selection.search.results.contains(selection.index) {
                makeFirstResponder(nil)
                selection.inspecting.toggle()
            }
            return true
        }
        if key == kVK_ANSI_F {
            selection.field?.selectText(nil)
            return true
        }
        let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                      kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        guard let position = digits.firstIndex(of: key) else { return false }
        if let index = selection.search.quickIndex(position + 1) {
            paste(clips[index].content)
        } else {
            NSSound.beep()
        }
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handleShortcut(event) || super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let key = Int(event.keyCode)
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            let editor = firstResponder as? NSTextView
            if editor?.hasMarkedText() == true { super.sendEvent(event); return }

            if handleShortcut(event) { return }

            if isEditing {
                if key == kVK_Escape { organize(.cancel) } else { super.sendEvent(event) }
                return
            }
            if let editor, editor.isFieldEditor {
                if selection.field?.currentEditor() === editor {
                    switch key {
                    case kVK_Return, kVK_ANSI_KeypadEnter: pasteSelected(plain: modifiers.contains(.shift))
                    case kVK_Tab: makeFirstResponder(nil)
                    case kVK_DownArrow, kVK_UpArrow:
                        makeFirstResponder(nil)
                        moveResult(key == kVK_DownArrow ? 1 : -1)
                    case kVK_Escape: escape()
                    default: super.sendEvent(event)
                    }
                } else if key == kVK_Escape {
                    makeFirstResponder(nil)
                } else {
                    super.sendEvent(event)
                }
                return
            }
            switch Int(event.keyCode) {
            case kVK_Escape:
                escape()
            case kVK_Tab:
                selection.field?.selectText(nil)
            case kVK_LeftArrow, kVK_RightArrow:
                let step = Int(event.keyCode) == kVK_LeftArrow ? -1 : 1
                if modifiers != [.shift] { selection.keyboardAnchor = nil; selection.keyboardLead = nil }
                if let next = selection.search.navigate(from: selection.index, by: step) {
                    if modifiers == [.shift], clips.indices.contains(selection.index), clips.indices.contains(next) {
                        let cursor = clips[selection.index].id
                        let anchor = selection.keyboardLead == cursor ? (selection.keyboardAnchor ?? cursor) : cursor
                        selection.marked.selectRange(from: anchor, to: clips[next].id, visible: selection.search.results.map { clips[$0].id })
                        selection.keyboardAnchor = anchor
                        selection.keyboardLead = clips[next].id
                    }
                    selection.index = next
                }
            case kVK_UpArrow, kVK_DownArrow:
                let step = Int(event.keyCode) == kVK_UpArrow ? -1 : 1
                selection.inspecting = false
                if selection.marked.ids.isEmpty { moveResult(step) }
                else { selection.navigate(step, moving: event.modifierFlags.contains(.option), in: clips) }
            case kVK_Delete, kVK_ForwardDelete:
                guard !event.isARepeat, clips.indices.contains(selection.index) else { return }
                selection.remove(clips[selection.index].id, in: clips)
            case kVK_Space:
                guard !event.isARepeat, clips.indices.contains(selection.index) else { return }
                guard selection.search.results.contains(selection.index) else { return }
                selection.marked.toggle(clips[selection.index].id)
            case kVK_Return, kVK_ANSI_KeypadEnter: pasteSelected(plain: modifiers.contains(.shift))
            default:
                if modifiers.isDisjoint(with: [.command, .control]),
                   !event.modifierFlags.contains(.function),
                   let characters = event.characters, !characters.isEmpty,
                   characters.rangeOfCharacter(from: .controlCharacters) == nil,
                   let field = selection.field, makeFirstResponder(field) {
                    (field.currentEditor() as? NSTextView)?.setSelectedRange(NSRange(location: field.stringValue.utf16.count, length: 0))
                }
                super.sendEvent(event)
            }
        } else {
            super.sendEvent(event)
        }
    }
}

private struct PanelGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let glass = NSVisualEffectView()
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        return glass
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private struct HistoryStrip: View {
    var clips: [Clip]
    var boards: [String]
    let persistent: Bool
    let organize: (LibraryAction) -> Void
    let paused: Bool
    @ObservedObject var selection: Selection
    let canPaste: Bool
    let paste: () -> Void
    let delete: (UUID) -> Void
    let startStack: () -> Void
    let close: () -> Void
    let resize: (Bool, Bool) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var glass: some View {
        let dark = scheme == .dark
        let base = dark ? Color(red: 0.06, green: 0.055, blue: 0.11) : Color.white
        return PanelGlass()
            .overlay(base.opacity(reduceTransparency ? 1 : (dark ? 0.36 : 0.32)))
            .overlay(LinearGradient(colors: [.white.opacity(dark ? 0.07 : 0.28), .clear],
                                    startPoint: .top, endPoint: .bottom))
    }

    private var header: some View {
        HStack(spacing: 10) {
            if paused {
                Image(systemName: "pause.circle.fill").help("Capture paused")
                    .accessibilityLabel("Capture paused")
            }
            Spacer(minLength: 0)
            SearchBox(clips: clips, selection: selection)
                .frame(minWidth: 90, idealWidth: 140, maxWidth: 170)
            if let title = selection.search.filterSummary {
                Button {
                    selection.filter(clips, query: selection.search.query, source: .all)
                } label: {
                    Label(title, systemImage: "xmark.circle.fill")
                }
                .frame(maxWidth: 150).help("Clear filters")
            }
            LibraryPicker(boards: boards, scope: selection.search.scope, choose: { scope in
                selection.filter(clips, query: "", source: .all, scope: scope)
            }, perform: organize)
            Spacer(minLength: 0)
            actions
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 22).frame(height: 52)
    }

    private var actions: some View {
        HStack(spacing: 16) {
            let count = selection.marked.ids.count
            if count > 0 {
                Button { selection.clearMarks() } label: {
                    Label("\(count) selected", systemImage: "xmark.circle.fill")
                }
                .foregroundStyle(.secondary)
                .help("Clear selection without deleting clips")
                .accessibilityLabel(count == 1 ? "Clear selection of 1 clip" : "Clear selection of \(count) clips")
            }

            if selection.stackActive {
                Button(action: startStack) {
                    Label(selection.stackActive ? "Cancel Stack" : "Start Stack", systemImage: "square.stack")
                }
                .help(selection.stackActive ? "Cancel the current stack" : "Start a stack (⇧⌘C)")
            }
            if count > 0 || selection.search.results.contains(selection.index) {
                Button(action: paste) {
                    HStack(spacing: 5) {
                        Text(canPaste ? (count > 1 ? "Paste All" : "Paste") : (count > 1 ? "Copy All" : "Copy"))
                        Image(systemName: "return").imageScale(.small).accessibilityHidden(true)
                    }
                }
                .buttonStyle(.borderedProminent)
                .help(selection.output(in: clips) == nil ? "Choose … → Start Stack to paste these items one at a time" :
                    (canPaste ? "Paste (Return) · Plain text (⇧Return)" : "Copy (Return) · Plain text (⇧Return)"))
                .disabled(selection.output(in: clips) == nil)
            }
            options
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(minWidth: selection.marked.ids.isEmpty ? 190 : nil, alignment: .trailing)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let draft = selection.draft {
                LibraryEditor(draft: draft, persistent: persistent, perform: organize)
            } else {
                header
                panelBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(glass)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(.white.opacity(0.15)).allowsHitTesting(false))
        .onChange(of: selection.marked.ids.count > 1) { resize($0 && selection.showSelectionDetails, selection.inspecting || selection.draft != nil) }
        .onChange(of: selection.inspecting || selection.draft != nil) { resize(selection.marked.ids.count > 1 && selection.showSelectionDetails, $0) }
        .onChange(of: selection.index) { _ in if selection.inspecting && selection.draft == nil { resize(selection.marked.ids.count > 1 && selection.showSelectionDetails, true) } }
        .onChange(of: selection.showSelectionDetails) { resize($0 && selection.marked.ids.count > 1, selection.inspecting || selection.draft != nil) }
        .onChange(of: selection.marked.ids.isEmpty) { if $0 { selection.showSelectionDetails = false } }
    }

    @ViewBuilder private var panelBody: some View {
        if selection.inspecting, clips.indices.contains(selection.index) {
            ClipInspector(clip: clips[selection.index], fileIndex: $selection.fileIndex, close: { selection.inspecting = false })
        } else {
            if selection.marked.ids.count > 1 && selection.showSelectionDetails {
                PastePreview(selection: selection, clips: clips, canPaste: canPaste, paste: paste)
                    .frame(height: 124)
            }
            if clips.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: paused ? "pause.circle" : "doc.on.clipboard").font(.largeTitle)
                    Text(paused ? "Resume capture in the CocoPaste menu" : "Copy something to get started")
                    Button("New Snippet…") { organize(.edit(LibraryDraft(.snippet(nil, nil)))) }
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    if selection.search.results.isEmpty {
                        VStack(spacing: 8) {
                            if selection.search.query.isEmpty && selection.search.source == .all && selection.search.kind == nil {
                                Text("No clips in \(selection.search.scope.title)")
                                Button("Browse History") { selection.filter(clips, query: "", source: .all, scope: .history) }
                            } else {
                                Label("No matching clips", systemImage: "magnifyingglass")
                                Button("Clear search and filters") { selection.filter(clips, query: "", source: .all) }
                            }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        cards
                    }
                    if selection.showSelectionDetails && !selection.marked.ids.isEmpty {
                        Divider()
                        OrderList(clips: clips, selection: selection)
                            .frame(width: 300)
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }

    private var options: some View {
        let search = selection.search
        let title = search.filterSummary
        return Menu {
            if !selection.marked.ids.isEmpty && !selection.stackActive {
                Button("Start Stack", action: startStack)
                Divider()
            }
            Button(selection.inspecting ? "Close Preview" : "Quick Look") {
                selection.field?.window?.makeFirstResponder(nil)
                selection.inspecting.toggle()
            }
            .disabled(!selection.search.results.contains(selection.index))
            Divider()
            sourcePicker
            Picker("Type", selection: Binding(
                get: { selection.search.kind },
                set: { selection.filter(clips, query: search.query, source: search.source, kind: $0) }
            )) {
                Text("All types").tag(ClipKind?.none)
                ForEach(ClipKind.allCases, id: \.self) { kind in
                    Text(kind.rawValue).tag(Optional(kind))
                }
            }.pickerStyle(.menu)
            if title != nil {
                Divider()
                Button("Clear filters") { selection.filter(clips, query: search.query, source: .all) }
            }
            Divider()
            Button("Close History", action: close)
        } label: {
            Image(systemName: "ellipsis").font(.headline)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 24)
        .accessibilityLabel("History options").help("Quick Look, filters and close")
    }

    private var sourcePicker: some View {
        let apps = Set(clips.compactMap(\.source)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return Picker("Source app", selection: Binding(
            get: { selection.search.source },
            set: { selection.filter(clips, query: selection.search.query, source: $0, kind: selection.search.kind) }
        )) {
            Text("All apps").tag(HistorySearch.Source.all)
            ForEach(apps, id: \.self) { app in
                Text(verbatim: app).tag(HistorySearch.Source.app(app))
            }
            if clips.contains(where: { $0.source == nil }) {
                Text("Unknown app").tag(HistorySearch.Source.unknown)
            }
        }
        .pickerStyle(.menu)
    }

    private var cards: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 18) {
                    ForEach(Array(selection.search.results.enumerated()), id: \.element) { offset, index in
                        ClipCard(clip: clips[index], focused: selection.index == index,
                                 hasMarked: !selection.marked.ids.isEmpty, position: selection.marked.position(of: clips[index].id),
                                 quickNumber: offset < 9 ? offset + 1 : nil)
                            .overlay {
                                CardClicks(content: clips[index].content) { flags, count in
                                    selection.click(index, in: clips, flags: flags)
                                    if count == 2 && flags.intersection([.command, .shift]).isEmpty {
                                        paste()
                                    }
                                }
                            }
                            .modifier(CardControls(clip: clips[index], boards: boards,
                                focused: selection.index == index,
                                number: selection.marked.position(of: clips[index].id),
                                toggle: { selection.click(index, in: clips, flags: .command) },
                                organize: organize, delete: { delete(clips[index].id) }))
                            .accessibilityAction(named: "Toggle selection") {
                                selection.click(index, in: clips, flags: .command)
                            }
                            .id(index)
                    }
                }.padding(.horizontal, 22).padding(.vertical, 6)
            }
            .onChange(of: selection.search.results) { results in
                if let first = results.first { proxy.scrollTo(first, anchor: .leading) }
            }
            .onChange(of: selection.index) { index in
                if selection.search.results.contains(index) { proxy.scrollTo(index) }
            }
            .onChange(of: selection.marked.ids.isEmpty) { empty in
                if !empty { proxy.scrollTo(selection.index) }
            }
        }
    }

}

private struct CardControls: ViewModifier {
    private final class Hover: ObservableObject {
        @Published var inside = false
    }

    @StateObject private var hover = Hover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let clip: Clip
    let boards: [String]
    let focused: Bool
    let number: Int?
    let toggle: () -> Void
    let organize: (LibraryAction) -> Void
    let delete: () -> Void

    func body(content: Content) -> some View {
        let visible = focused || hover.inside || voiceOver
        return content
            .overlay(alignment: .bottomTrailing) {
                Button(action: toggle) {
                    OrderBadge(number: number, onHeader: false)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MarkButtonStyle())
                .accessibilityLabel(number.map { "Remove item \($0) from selection" } ?? "Add to selection")
                .help("Toggle selection (Space)")
                .padding(8)
                .opacity(visible || number != nil ? 1 : 0)
            }
            .overlay(alignment: .bottomTrailing) {
                ClipMenu(clip: clip, boards: boards, perform: organize, delete: delete)
                    .padding(12)
                    .padding(.trailing, 40)
                    .opacity(visible ? 1 : 0)
            }
            .offset(y: hover.inside && !reduceMotion ? -2 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hover.inside)
            .onHover { hover.inside = $0 }
            .onDisappear { hover.inside = false }
    }
}

private struct MarkButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.84 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.21, dampingFraction: 0.72),
                       value: configuration.isPressed)
    }
}

private struct OrderBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: Int?
    var onHeader = false

    var body: some View {
        ZStack {
            if let number {
                Text(String(number)).font(.caption.bold().monospacedDigit())
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .foregroundStyle(onHeader ? Color.black : .white)
                    .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
                    .background(onHeader ? Color.white : .accentColor, in: Capsule())
                    .accessibilityLabel("Selection number \(number)")
                    .transition(.scale(scale: 0.82).combined(with: .opacity))
            } else {
                Image(systemName: "plus.circle").font(.system(size: 19))
                    .foregroundStyle(onHeader ? Color.white.opacity(0.88) : .secondary)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: number)
    }
}

@MainActor
private enum AppIcons {
    final class Style {
        let icon: NSImage
        let tint: Color?

        init(icon: NSImage) {
            self.icon = icon
            var sample = CGRect(x: 0, y: 0, width: 32, height: 32)
            tint = icon.cgImage(forProposedRect: &sample, context: nil, hints: nil)
                .flatMap(IconTint.color).map { Color(nsColor: $0) }
        }
    }

    static let cache: NSCache<NSString, Style> = {
        let cache = NSCache<NSString, Style>()
        cache.countLimit = 64
        return cache
    }()

    static func style(_ id: String?) -> Style? {
        guard let id else { return nil }
        if let cached = cache.object(forKey: id as NSString) { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let style = Style(icon: NSWorkspace.shared.icon(forFile: url.path))
        cache.setObject(style, forKey: id as NSString)
        return style
    }
}

// Serialize ImageIO work so opening a row of large screenshots never starts
// several full-size decodes at once. Only visible cards keep their previews.
private actor FileCardDecoder {
    static let shared = FileCardDecoder()

    func decode(_ url: URL) -> CGImage? {
        guard url.isFileURL, !Task.isCancelled,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private struct FileCardPreview: View {
    let url: URL
    let label: String
    private final class Preview: ObservableObject {
        @Published var bitmap: CGImage?
    }
    @StateObject private var preview = Preview()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let bitmap = preview.bitmap {
                Image(decorative: bitmap, scale: 1).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "doc").foregroundStyle(.secondary)
                Text(label).lineLimit(preview.bitmap == nil ? 4 : 1).truncationMode(.middle)
            }
            .font(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: url) {
            let result = await FileCardDecoder.shared.decode(url)
            if !Task.isCancelled { preview.bitmap = result }
        }
        .onDisappear { preview.bitmap = nil }
    }
}

private actor CardDecoder {
    static let shared = CardDecoder()

    func decode(_ image: ClipImage) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return image.thumbnail(maxPixels: 480)
    }
}

private struct CardThumbnail: View {
    let image: ClipImage
    private final class Preview: ObservableObject {
        @Published var bitmap: CGImage?
    }
    @StateObject private var preview = Preview()

    var body: some View {
        Group {
            if let bitmap = preview.bitmap {
                Image(decorative: bitmap, scale: 1).resizable().scaledToFit()
            } else {
                Image(systemName: "photo").font(.title).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            let result = await CardDecoder.shared.decode(image)
            if !Task.isCancelled { preview.bitmap = result }
        }
        .onDisappear { preview.bitmap = nil }
    }
}

private struct ClipCard: View {
    let clip: Clip
    let focused: Bool
    let hasMarked: Bool
    let position: Int?
    let quickNumber: Int?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fallbackTint: Color {
        if clip.details.snippet { return Color(red: 0.73, green: 0.31, blue: 0.04) }
        switch clip.content.kind {
        case .image: return Color(red: 0.55, green: 0.29, blue: 0.76)
        case .link: return Color(red: 0.04, green: 0.47, blue: 0.46)
        case .files: return Color(red: 0.24, green: 0.37, blue: 0.76)
        case .rich: return Color(red: 0.72, green: 0.24, blue: 0.39)
        case .text: return Color(red: 0.24, green: 0.32, blue: 0.46)
        }
    }

    var body: some View {
        let app = AppIcons.style(clip.bundleID)
        let tint = app.map { $0.tint ?? Color.gray } ?? fallbackTint
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(verbatim: clip.details.title ?? (clip.content.kind == .rich ? "Text" : clip.content.kind.rawValue))
                            .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if clip.pinned {
                            Image(systemName: clip.details.favorite ? "star.fill" : "pin.fill")
                                .imageScale(.small).accessibilityLabel(clip.details.favorite ? "Favorite" : "Pinned")
                        }
                    }
                    Text(clip.copiedAt, style: .relative)
                        .font(.system(size: 11)).opacity(0.8).lineLimit(1)
                }
                .padding(.leading, 12)
                Spacer(minLength: 0)
                if let icon = app?.icon {
                    Image(nsImage: icon).resizable().scaledToFit()
                        .frame(width: 32, height: 32).padding(.trailing, 12).accessibilityHidden(true)
                }
            }
            .foregroundStyle(.white)
            .frame(height: 48)
            .background(tint).clipped()
            VStack(alignment: .leading, spacing: 8) {
                if let image = clip.image {
                    CardThumbnail(image: image)
                        .id(clip.id)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .accessibilityLabel(clip.text)
                } else if let files = clip.files, files.count == 1, files[0].isFileURL,
                          !files[0].hasDirectoryPath,
                          UTType(filenameExtension: files[0].pathExtension)?.conforms(to: .image) == true {
                    FileCardPreview(url: files[0], label: clip.text)
                        .id(clip.id)
                        .accessibilityLabel(clip.text)
                } else {
                    HStack(alignment: .top) {
                        if clip.files != nil {
                            Image(systemName: clip.files?.first?.hasDirectoryPath == true ? "folder.fill" : "doc.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                        let preview = String(clip.text.prefix(512))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: preview.allSatisfy(\.isWhitespace) ? "(Whitespace)" : preview)
                                .font(.system(size: 15,
                                              design: clip.details.snippet ? .monospaced : .default))
                                .lineSpacing(2).lineLimit(7)
                            if let url = clip.url, url != clip.text {
                                Text(verbatim: String(url.prefix(256))).font(.callout)
                                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                            }
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                HStack {
                    Spacer(minLength: 0)
                    if let image = clip.image {
                        Text(verbatim: "\(image.width) × \(image.height)").frame(maxWidth: 75).help("\(image.width) × \(image.height)")
                    } else if let files = clip.files {
                        Text(files.count == 1 ? "1 item" : "\(files.count) items").frame(maxWidth: 75).help(files.count == 1 ? "1 item" : "\(files.count) items")
                    } else {
                        Text("\(clip.text.count) characters").frame(maxWidth: 75).help("\(clip.text.count) characters")
                    }
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                .overlay(alignment: .leading) {
                    if let quickNumber {
                        Text("⌘\(quickNumber)").monospacedDigit().fixedSize()
                            .help("Quick paste this clip alone")
                    }
                }
            }
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 10)
        }
        .frame(width: 232)
        .background(scheme == .dark ? Color(red: 0.17, green: 0.17, blue: 0.18) : .white)
        .clipShape(shape)
        .shadow(color: .black.opacity(scheme == .dark ? 0.19 : 0.09), radius: 5, y: 2)
        .overlay(shape.fill(Color.accentColor.opacity(position == nil ? 0 : (scheme == .dark ? 0.24 : 0.16))).allowsHitTesting(false))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: position != nil)
        .overlay(shape.strokeBorder(.white.opacity(0.09)))
        .overlay(shape.inset(by: -2).stroke(focused ? Color.primary.opacity(0.8) : (position != nil ? Color.accentColor : Color.clear), lineWidth: 3))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(position != nil ? .isSelected : [])
    }
}

// Read modifiers from the actual click, even if the key is released before mouse-up.
private struct CardClicks: NSViewRepresentable {
    let content: ClipContent
    let action: (NSEvent.ModifierFlags, Int) -> Void

    func makeNSView(context: Context) -> DragSurface { DragSurface() }
    func updateNSView(_ view: DragSurface, context: Context) {
        view.action = action
        view.content = content
    }
}

private struct OrderList: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let clips: [Clip]
    @ObservedObject var selection: Selection

    private var focused: UUID? {
        let id = clips[selection.index].id
        return selection.marked.ids.contains(id) ? id : nil
    }

    private var rowSelection: Binding<UUID?> {
        Binding(get: { focused }, set: { id in
            if let id { selection.focus(id, in: clips) }
        })
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("Paste order").font(.headline)
                Spacer()
                Button { selection.marked.reverse() } label: {
                    Label("Reverse", systemImage: "arrow.up.arrow.down")
                }
                .controlSize(.small)
                .disabled(selection.marked.ids.count < 2)
            }
            .padding(.horizontal, 12)

            ScrollViewReader { proxy in
                List(selection: rowSelection) {
                    ForEach(selection.marked.ids, id: \.self) { id in
                        row(id).tag(id).id(id)
                    }
                    .onMove { offsets, gap in
                        guard let source = offsets.first, offsets.count == 1, selection.marked.ids.indices.contains(source) else { return }
                        let id = selection.marked.ids[source]
                        selection.marked.move(from: source, toGap: gap)
                        selection.focus(id, in: clips)
                    }
                }
                .listStyle(.plain)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selection.marked.ids)
                .scrollContentBackground(.hidden)
                .onAppear { if let focused { proxy.scrollTo(focused) } }
                .onChange(of: focused) { if let id = $0 { proxy.scrollTo(id) } }
                .onChange(of: selection.marked.ids) { _ in
                    if let focused { proxy.scrollTo(focused) }
                }
            }

            Text("Drag or ⌥↑ / ⌥↓ to move · Delete to remove")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func row(_ id: UUID) -> some View {
        if let clip = clips.first(where: { $0.id == id }),
           let number = selection.marked.position(of: id) {
            let preview = (clip.details.title ?? clip.text).prefix(120).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            HStack(spacing: 7) {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                OrderBadge(number: number)
                Text(verbatim: preview.isEmpty ? "(Whitespace)" : preview)
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Button { selection.remove(id, in: clips) } label: {
                    Image(systemName: "xmark.circle")
                }
                .buttonStyle(.borderless)
                .help("Remove from selection")
                .accessibilityLabel("Remove item \(number) from selection")
            }
            .contentShape(Rectangle())
        }
    }
}

private struct PastePreview: View {
    @ObservedObject var selection: Selection
    let clips: [Clip]
    let canPaste: Bool
    let paste: () -> Void
    @FocusState private var editing: Bool

    var body: some View {
        let combined = selection.output(in: clips)
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Preview").font(.headline)
                ScrollView {
                    Text(verbatim: combined?.text ?? "Use Start Stack to paste these items one at a time. Images and mixed types cannot be combined.")
                        .font(.system(.body, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 7) {
                if combined?.isText == true {
                    Picker("Separator", selection: $selection.separator) {
                        ForEach(PasteSeparator.allCases, id: \.self) { separator in
                            Text(separator.rawValue).tag(separator)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selection.separator) { editing = $0 == .custom }
                    if selection.separator == .custom {
                        TextField("Text between clips", text: $selection.custom)
                            .textFieldStyle(.roundedBorder)
                            .focused($editing)
                            .onSubmit(paste)
                    }
                } else if let files = combined?.files {
                    Label("\(files.count) file references", systemImage: "folder")
                }
                Spacer(minLength: 0)
                Button(action: paste) {
                    Label(canPaste ? "Paste All" : "Copy All", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(combined == nil)
            }
            .frame(width: 270)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }
}

private struct SearchBox: NSViewRepresentable {
    let clips: [Clip]
    @ObservedObject var selection: Selection

    final class Field: NSSearchField {
        var changed: ((String) -> Void)?
        @objc func updateQuery() { changed?(stringValue) }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.placeholderString = "Search"
        field.isBezeled = true
        field.drawsBackground = true
        field.focusRingType = .none
        field.sendsWholeSearchString = false
        field.sendsSearchStringImmediately = true
        field.maximumRecents = 0
        field.target = field
        field.action = #selector(Field.updateQuery)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        selection.field = field
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        selection.field = field
        if field.stringValue != selection.search.query { field.stringValue = selection.search.query }
        field.changed = { [weak selection] query in
            guard let selection, query != selection.search.query else { return }
            selection.filter(clips, query: query, source: selection.search.source, kind: selection.search.kind)
        }
    }
}
