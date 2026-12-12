import Foundation

/// The panel closes between writing the clipboard and sending the shortcut.
@MainActor
public struct PendingPaste {
    public enum Result { case sent, copied, clipboardChanged }

    private let board: TextClipboard
    private let revision: Int
    private let target: pid_t?

    init(board: TextClipboard, revision: Int, target: pid_t?) {
        self.board = board
        self.revision = revision
        self.target = target
    }

    public func finish(frontmost: pid_t?, allowed: Bool, send: (pid_t) -> Bool) -> Result {
        guard board.changeCount == revision else { return .clipboardChanged }
        guard allowed, let target, target > 0, target == frontmost,
              send(target) else { return .copied }
        return .sent
    }
}
