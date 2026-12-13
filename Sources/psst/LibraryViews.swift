import ClipboardCore
import SwiftUI

enum LibraryAction {
    case favorite(Clip)
    case membership(UUID, String)
    case edit(LibraryDraft)
    case save(LibraryDraft)
    case cancel
}

final class LibraryDraft: ObservableObject {
    enum Mode {
        case board(String?, UUID?)
        case deleteBoard(String)
        case rename(UUID)
        case snippet(UUID?, String?)
    }

    let mode: Mode
    let originalID: UUID?
    var sourceID: UUID? {
        switch mode {
        case .rename(let id): return id
        case .board(_, let id): return id
        case .snippet(let id, _): return id ?? originalID
        case .deleteBoard: return nil
        }
    }
    @Published var name: String
    @Published var text: String
    @Published var error = ""

    init(_ mode: Mode, name: String = "", text: String = "", originalID: UUID? = nil) {
        self.originalID = originalID
        self.mode = mode
        self.name = name
        self.text = text
    }

    var heading: String {
        switch mode {
        case .board(let old, _): return old == nil ? "New pinboard" : "Rename pinboard"
        case .deleteBoard(let name): return "Delete “\(name)”?"
        case .rename: return "Rename clip"
        case .snippet(let id, _): return id == nil ? "New snippet" : "Edit snippet"
        }
    }
}

struct LibraryEditor: View {
    @ObservedObject var draft: LibraryDraft
    let persistent: Bool
    let perform: (LibraryAction) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(draft.heading).font(.title2.bold())
            if case .deleteBoard = draft.mode {
                Text("Clips stay in history. Those without another pin become subject to expiration and history limits immediately.")
            } else {
                TextField("Name", text: $draft.name)
                    .textFieldStyle(.roundedBorder).focused($focused)
                    .onSubmit { perform(.save(draft)) }
                if case .snippet = draft.mode {
                    TextEditor(text: $draft.text)
                        .font(.body).padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel("Snippet text")
                }
            }
            if draft.originalID != nil, case .snippet(nil, _) = draft.mode {
                Text("Saves an independent plain-text copy. Removing the original or excluding its app will not remove the snippet.").font(.callout)
            }
            if !draft.error.isEmpty { Text(draft.error).foregroundStyle(.red) }
            Text(persistent ? "Saved locally on this Mac." : "Memory only. Enable local history in Privacy & Retention to keep changes after quit.")
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                Spacer()
                Button("Cancel") { perform(.cancel) }
                if case .deleteBoard = draft.mode {
                    Button("Delete pinboard", role: .destructive) { perform(.save(draft)) }
                } else {
                    Button("Save") { perform(.save(draft)) }
                        .buttonStyle(.borderedProminent).help("Save (⌘Return)")
                }
            }
        }
        .padding(24).frame(maxWidth: 660, maxHeight: .infinity)
        .onAppear { focused = true }
    }
}

struct LibraryPicker: View {
    let boards: [String]
    let scope: LibraryScope
    let choose: (LibraryScope) -> Void
    let perform: (LibraryAction) -> Void

    private func tab(_ item: LibraryScope, color: Color? = nil) -> some View {
        Button { choose(item) } label: {
            HStack(spacing: 6) {
                if let color {
                    Circle().fill(color).frame(width: 10, height: 10)
                } else {
                    Image(systemName: "clock.arrow.circlepath")
                }
                Text(verbatim: item.title).lineLimit(1).frame(maxWidth: 140)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 11).frame(height: 28)
            .background(Color.primary.opacity(scope == item ? 0.10 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(scope == item ? .isSelected : [])
    }

    var body: some View {
        HStack(spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    tab(.history)
                    tab(.favorites, color: .pink)
                    tab(.snippets, color: .orange)
                    ForEach(Array(boards.prefix(4).enumerated()), id: \.element) { i, name in
                        tab(.board(name), color: [Color.purple, .teal, .blue, .green][i])
                    }
                    if case .board(let active) = scope, !boards.prefix(4).contains(active) {
                        tab(scope, color: .indigo)
                    }
                }.fixedSize()
                HStack(spacing: 3) {
                    tab(.history)
                    if case .board = scope {
                        tab(scope, color: .indigo)
                    } else {
                        tab(.favorites, color: .pink)
                        tab(.snippets, color: .orange)
                    }
                }.fixedSize()
                tab(scope, color: scope == .history ? nil : .indigo).fixedSize()
                Color.clear.frame(width: 0)
            }
            libraryMenu
        }
    }

    private var libraryMenu: some View {
        Menu {
            Button("History") { choose(.history) }
            Button("Favorites") { choose(.favorites) }
            Button("Snippets") { choose(.snippets) }
            Divider()
            ForEach(boards, id: \.self) { name in
                Button(name) { choose(.board(name)) }
            }
            Divider()
            Button("New Pinboard…") { perform(.edit(LibraryDraft(.board(nil, nil)))) }
            Button("New Snippet…") {
                let board: String?
                if case .board(let name) = scope { board = name } else { board = nil }
                perform(.edit(LibraryDraft(.snippet(nil, board))))
            }
            if case .board(let name) = scope {
                Divider()
                Button("Rename Pinboard…") { perform(.edit(LibraryDraft(.board(name, nil), name: name))) }
                Button("Delete Pinboard…") { perform(.edit(LibraryDraft(.deleteBoard(name)))) }
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 15, weight: .medium))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 24)
        .accessibilityLabel("Library and new items")
        .help("History, favorites, snippets and pinboards")
    }
}

struct ClipMenu: View {
    let clip: Clip
    let boards: [String]
    let perform: (LibraryAction) -> Void
    let delete: () -> Void

    var body: some View {
        Menu {
            Button(clip.details.favorite ? "Remove from Favorites" : "Add to Favorites") {
                perform(.favorite(clip))
            }
            Menu("Pinboards") {
                ForEach(boards, id: \.self) { name in
                    Button {
                        perform(.membership(clip.id, name))
                    } label: {
                        Label(name, systemImage: clip.details.boards.contains(name) ? "checkmark" : "pin")
                    }
                }
                Button("Pin to New Board…") { perform(.edit(LibraryDraft(.board(nil, clip.id)))) }
            }
            Button("Rename…") {
                perform(.edit(LibraryDraft(.rename(clip.id), name: clip.details.title ?? "")))
            }
            if clip.content.isText {
                Button(clip.details.snippet ? "Edit Snippet…" : "Save as Snippet…") {
                    let id = clip.details.snippet ? clip.id : nil
                    perform(.edit(LibraryDraft(.snippet(id, nil), name: clip.details.title ?? "", text: clip.text, originalID: clip.id)))
                }
            }
            Divider()
            Button("Delete from History", role: .destructive, action: delete)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 22)
        .accessibilityLabel("Organize clip")
        .help("Favorite, pin, rename or delete")
    }
}
