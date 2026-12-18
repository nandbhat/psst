import AppKit
import ClipboardCore
import Quartz
import SwiftUI

private struct QuickLookFile: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        QLPreviewView(frame: .zero, style: .normal)!
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        view.previewItem = url as NSURL
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.close()
    }
}

struct ClipInspector: View {
    let clip: Clip
    @Binding var fileIndex: Int
    let close: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Quick Look").font(.headline)
                Spacer()
                Button { close() } label: { Label("Close", systemImage: "xmark") }
                    .help("Close Quick Look (Esc)")
            }
            if let files = clip.files, !files.isEmpty {
                let index = min(fileIndex, files.count - 1)
                let url = files[index]
                HStack {
                    Text(verbatim: url.path).lineLimit(1).truncationMode(.middle)
                    if files.count > 1 {
                        Button { fileIndex = index - 1 } label: { Image(systemName: "chevron.left") }
                            .disabled(index == 0).accessibilityLabel("Previous file")
                        Text("\(index + 1) of \(files.count)").monospacedDigit()
                        Button { fileIndex = index + 1 } label: { Image(systemName: "chevron.right") }
                            .disabled(index == files.count - 1).accessibilityLabel("Next file")
                    }
                }
                if url.isFileURL && FileManager.default.fileExists(atPath: url.path) {
                    QuickLookFile(url: url).id(url)
                } else {
                    Label("Original file unavailable", systemImage: "exclamationmark.triangle")
                }
            } else if let image = clip.image {
                if let bitmap = image.thumbnail(maxPixels: 2400) {
                    Image(decorative: bitmap, scale: 1).resizable().scaledToFit()
                }
                Text(clip.text).foregroundStyle(.secondary)
            } else {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            if let url = clip.url, url != clip.text {
                                Text(verbatim: url).foregroundStyle(Color.accentColor)
                            }
                            Text(verbatim: clip.text).font(.title3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: 820, alignment: .leading)
                        .frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - 16), alignment: .center)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .padding([.horizontal, .bottom], 16)
    }
}

// The drag publishes the same types as copy. Never offer move or delete for originals.
final class DragSurface: NSView, NSDraggingSource {
    var action: ((NSEvent.ModifierFlags, Int) -> Void)?
    var content: ClipContent?
    private var press: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) { press = event }

    override func mouseUp(with event: NSEvent) {
        defer { press = nil }
        guard let press, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        action?(press.modifierFlags, press.clickCount)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press, let content else { return }
        let point = event.locationInWindow
        guard hypot(point.x - press.locationInWindow.x, point.y - press.locationInWindow.y) > 5 else { return }
        self.press = nil
        guard content.filesAvailable, let writers = content.pasteboardItems() else {
            NSSound.beep()
            return
        }
        let location = convert(point, from: nil)
        let thumbnail = content.image?.thumbnail(maxPixels: 160).map { NSImage(cgImage: $0, size: .zero) }
        let items = writers.enumerated().map { index, writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            let symbol = content.files == nil ? "doc.on.doc.fill" : "doc.fill"
            let icon = thumbnail ?? NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            let offset = CGFloat(min(index, 5)) * 3
            item.setDraggingFrame(NSRect(x: location.x - 20 + offset, y: location.y - 20 + offset,
                                          width: 42, height: 42), contents: icon)
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { (window as? HistoryPanel)?.dismiss() }
    }
}
