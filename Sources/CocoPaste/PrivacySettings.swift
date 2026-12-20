import AppKit
import ClipboardCore
import SwiftUI
import UniformTypeIdentifiers

final class SettingsDraft: ObservableObject {
    @Published var policy: HistoryPolicy
    init(_ policy: HistoryPolicy) { self.policy = policy }
}

private final class SettingsNavigation: ObservableObject {
    @Published var page = 0
}

struct PrivacySettings: View {
    @ObservedObject var draft: SettingsDraft
    @StateObject private var navigation = SettingsNavigation()
    let apply: (HistoryPolicy) -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("History & Privacy").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).padding(.bottom, 12)
                navItem("History", "clock.arrow.circlepath", 0)
                navItem("Limits", "slider.horizontal.3", 1)
                navItem("Ignored Apps", "app.badge", 2)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14).frame(width: 180).frame(maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(navigation.page == 0 ? "History" : navigation.page == 1 ? "Limits" : "Ignored Apps")
                    .font(.system(size: 20, weight: .semibold)).padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 8)
                Form {
                    if navigation.page == 0 {
                        Section {
                            Toggle("Save encrypted history on this Mac", isOn: $draft.policy.persistent).toggleStyle(.switch)
                            Text("CocoPaste encrypts clips and board names with a key in your login Keychain. Turning saving off deletes the local database. Clips in memory disappear when you quit.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        } header: { Text("Saving history") }
                    } else if navigation.page == 1 {
                        Section {
                            Picker("Maximum recent clips", selection: $draft.policy.maxItems) {
                                ForEach([10, 25, 50, 100, 250, 500], id: \.self) { count in Text("\(count) clips").tag(count) }
                            }
                            Picker("Maximum history size", selection: $draft.policy.maxBytes) {
                                ForEach([1, 5, 10, 25, 50, 100], id: \.self) { size in Text("\(size) MiB").tag(size * 1024 * 1024) }
                            }
                            Picker("Remove recent clips after", selection: $draft.policy.lifetime) {
                                Text("Never").tag(0.0)
                                Text("15 minutes").tag(900.0)
                                Text("1 hour").tag(3600.0)
                                Text("1 day").tag(86400.0)
                                Text("7 days").tag(604800.0)
                                Text("30 days").tag(2592000.0)
                            }
                            Text("Limits remove unpinned clips. Favorites, snippets and pinboard clips do not expire or clear with history. They count toward the size limit. Ignoring an app also removes its clips.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        } header: { Text("History limits") }
                    } else {
                        Section {
                            ForEach(draft.policy.excludedApps.keys.sorted(), id: \.self) { id in
                                HStack {
                                    Text(draft.policy.excludedApps[id] ?? id).help(id)
                                    Spacer()
                                    Button("Remove") { draft.policy.excludedApps[id] = nil }
                                }
                            }
                            Button("Choose apps...", action: chooseApps)
                            Text("Applying removes existing clips CocoPaste associates with these apps and skips new ones. CocoPaste checks the frontmost app and may miss quick switches. Pause capture during sensitive work.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        } header: { Text("Apps to ignore") }
                    }
                }.formStyle(.grouped)
                Divider()
                HStack {
                    Spacer()
                    Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                    Button("Apply changes") { apply(draft.policy) }.keyboardShortcut(.defaultAction)
                }.padding()
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.frame(width: 720, height: 520)
    }

    private func navItem(_ title: String, _ symbol: String, _ page: Int) -> some View {
        Button { navigation.page = page } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(navigation.page == page ? Color.accentColor.opacity(0.2) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain)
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
