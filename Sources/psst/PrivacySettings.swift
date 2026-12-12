import AppKit
import ClipboardCore
import SwiftUI
import UniformTypeIdentifiers

final class SettingsDraft: ObservableObject {
    @Published var policy: HistoryPolicy
    init(_ policy: HistoryPolicy) { self.policy = policy }
}

struct PrivacySettings: View {
    @ObservedObject var draft: SettingsDraft
    let apply: (HistoryPolicy) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Save history on this Mac", isOn: $draft.policy.persistent)
                    Text("Off keeps clips in memory until quit and removes the saved database. On saves current and future clips in an unencrypted local SQLite file.")
                        .font(.callout).foregroundStyle(.secondary)
                } header: { Text("Storage") }

                Section {
                    Picker("Unpinned history", selection: $draft.policy.maxItems) {
                        ForEach([10, 25, 50, 100, 250, 500], id: \.self) { count in
                            Text("\(count) clips").tag(count)
                        }
                    }
                    Picker("History size limit", selection: $draft.policy.maxBytes) {
                        ForEach([1, 5, 10, 25, 50, 100], id: \.self) { size in
                            Text("\(size) MiB").tag(size * 1024 * 1024)
                        }
                    }
                    Picker("Expire unpinned clips after", selection: $draft.policy.lifetime) {
                        Text("Never").tag(0.0)
                        Text("15 minutes").tag(900.0)
                        Text("1 hour").tag(3600.0)
                        Text("1 day").tag(86400.0)
                        Text("7 days").tag(604800.0)
                        Text("30 days").tag(2592000.0)
                    }
                    Text("Favorites, snippets and pinboard clips survive expiry and ordinary clearing. They count toward the size limit. App exclusions still remove them. All clips disappear on quit unless local storage is on.")
                        .font(.callout).foregroundStyle(.secondary)
                } header: { Text("Retention") }

                Section {
                    ForEach(draft.policy.excludedApps.keys.sorted(), id: \.self) { id in
                        HStack {
                            Text(draft.policy.excludedApps[id] ?? id).help(id)
                            Spacer()
                            Button("Remove") { draft.policy.excludedApps[id] = nil }
                        }
                    }
                    Button("Choose Applications…", action: chooseApps)
                    Text("Applying removes existing clips attributed to these apps and skips new ones. App detection uses the frontmost app and can miss fast switches. Pause capture for sensitive work.")
                        .font(.callout).foregroundStyle(.secondary)
                } header: { Text("Excluded apps") }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Apply") { apply(draft.policy) }.keyboardShortcut(.defaultAction)
            }.padding()
        }.frame(width: 490, height: 570)
    }

    private func chooseApps() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.applicationBundle]
        picker.directoryURL = URL(fileURLWithPath: "/Applications")
        picker.allowsMultipleSelection = true
        picker.prompt = "Exclude"
        guard picker.runModal() == .OK else { return }
        for url in picker.urls {
            if let id = Bundle(url: url)?.bundleIdentifier {
                draft.policy.excludedApps[id] = url.deletingPathExtension().lastPathComponent
            } else {
                let alert = NSAlert()
                alert.messageText = "Cannot exclude \(url.lastPathComponent)"
                alert.informativeText = "The application has no readable bundle identifier."
                alert.runModal()
            }
        }
    }
}
