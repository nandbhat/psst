import Foundation

/// The panel closes between writing the clipboard and sending the shortcut.
@MainActor
public final class PendingPaste {
    public enum Result { case sent, copied, clipboardChanged, alreadyFinished }

    private let board: TextClipboard
    private let revision: Int
    private let target: pid_t?
    private var finished = false

    init(board: TextClipboard, revision: Int, target: pid_t?) {
        self.board = board
        self.revision = revision
        self.target = target
    }

    public func finish(frontmost: @autoclosure () -> pid_t?, allowed: Bool,
                       focusMatches: () -> Bool = { true }, send: (pid_t) -> Bool) -> Result {
        guard !finished else { return .alreadyFinished }
        finished = true
        guard board.changeCount == revision else { return .clipboardChanged }
        guard allowed, let target, target > 0, target == frontmost() else { return .copied }
        let sameFocus = focusMatches()
        // The accessibility lookup can take time. Recheck both before sending.
        guard board.changeCount == revision else { return .clipboardChanged }
        guard sameFocus, target == frontmost(), send(target) else { return .copied }
        return .sent
    }
}
