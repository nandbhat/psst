import AppKit
import Carbon
import ClipboardCore
import SwiftUI

// Some apps expose only the focused window, or no Accessibility element at all.
// Compare the most specific target we can observe, without reading field values.
@MainActor
struct PasteFocus {
    private let app: AXUIElement
    private let attribute: CFString
    private let element: CFTypeRef

    init?(pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.04)
        for attribute in [kAXFocusedUIElementAttribute, kAXFocusedWindowAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(app, attribute as CFString, &value) == .success, let value {
                self.app = app
                self.attribute = attribute as CFString
                element = value
                return
            }
        }
        return nil
    }

    func matches() -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, attribute, &value) == .success, let value else { return false }
        return CFEqual(element, value)
    }
}

@MainActor
enum DirectPaste {
    static var allowed: Bool {
        AXIsProcessTrusted() && CGPreflightPostEventAccess()
    }

    static func send(to pid: pid_t) -> Bool {
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return false }
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(pid)
        }
        return true
    }
}

// Never take focus or show clipboard contents in feedback.
final class PasteNotice: NSPanel {
    init(message: String, anchor: NSRect, besideStack: Bool = false) {
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        let host = NSHostingView(rootView: Text(message).font(.headline)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule()))
        let size = host.fittingSize
        var rect = NSRect(x: anchor.midX - size.width / 2, y: anchor.minY + 16,
                          width: size.width, height: size.height)
        if besideStack, let screen = NSScreen.screens.first(where: {
            $0.frame.contains(NSPoint(x: anchor.midX, y: anchor.midY))
        }) ?? NSScreen.main {
            rect = PanelLayout.noticeFrame(size: size, stack: anchor, screen: screen.visibleFrame)
        }
        setFrame(rect, display: false)
        contentView = host
        orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in orderOut(nil) }
    }
}
