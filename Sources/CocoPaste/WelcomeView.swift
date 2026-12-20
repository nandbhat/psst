import ApplicationServices
import SwiftUI
import AppKit

@MainActor
private final class WelcomeOptions: ObservableObject {
    @Published var saveHistory = false
    @Published var directPaste = DirectPaste.allowed
}

struct WelcomeView: View {
    let shortcut: String
    let shortcutAvailable: Bool
    let firstRun: Bool
    let openSettings: () -> Void
    let finish: (Bool) -> Void
    @StateObject private var options = WelcomeOptions()

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().interpolation(.high).frame(width: 68, height: 68)
                .accessibilityHidden(true)
            Text("Welcome to CocoPaste").font(.system(size: 25, weight: .bold))
            VStack(alignment: .leading, spacing: 14) {
                Label(shortcutAvailable ? "Open history with \(shortcut)" : "Open history from the menu bar",
                      systemImage: "rectangle.stack").font(.headline)
                Text("Copy as usual, then open history. Type to search, use the arrows to pick a clip and press Return.")
                    .foregroundStyle(.secondary)
                Divider()
                if firstRun {
                    Toggle("Save encrypted history on this Mac", isOn: $options.saveHistory)
                        .toggleStyle(.switch).font(.headline)
                    Text(options.saveHistory
                         ? "Clips and board names are encrypted with a key in your Mac’s Keychain. Pause capture before copying secrets."
                         : "History stays in memory and clears when you quit. Pause capture before copying secrets.")
                        .foregroundStyle(.secondary)
                } else {
                    Button("History & Privacy…", action: openSettings)
                    Text("Choose how long to keep clips and which apps to ignore. Pause capture from the menu bar.")
                        .foregroundStyle(.secondary)
                }
                Divider()
                HStack {
                    Label(options.directPaste ? "Direct Paste is ready" : "Direct Paste is optional",
                          systemImage: options.directPaste ? "checkmark.circle" : "hand.raised").font(.headline)
                    Spacer()
                    if !options.directPaste { Button("Set Up…", action: requestDirectPaste) }
                }
                Text(options.directPaste
                     ? "Return pastes into your previous app. You can change Accessibility access in System Settings."
                     : "Return copies the clip. Press ⌘V to paste. For one-step pasting, Accessibility lets CocoPaste control other apps and monitor input.")
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
            Button(firstRun ? "Get Started" : "Done") { finish(options.saveHistory) }
                .keyboardShortcut(.defaultAction).controlSize(.large)
            if firstRun {
                Text("Capture starts when you click Get Started.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(width: 440)
        .padding(30)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            options.directPaste = DirectPaste.allowed
        }
    }

    private func requestDirectPaste() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

}
