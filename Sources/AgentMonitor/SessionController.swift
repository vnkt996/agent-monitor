import Foundation
import Darwin

struct SessionController {
    /// UI supplies confirmation; identity is revalidated before reaching this operation.
    func terminate(_ session: AgentSession) async throws {
        guard session.source.isLocal, session.pid > 1, session.pid != getpid(), let birth = session.processStartTime else { throw CommandError.failed("The local process identity cannot be safely validated.") }
        let fresh = try await ProcessScanner().scan()
        guard fresh.contains(where: { $0.pid == session.pid && $0.processStartTime == birth && $0.provider == session.provider && $0.tty == session.tty }) else { throw CommandError.failed("This chat changed or closed. Try again after the next update.") }
        guard kill(session.pid, SIGTERM) == 0 else { throw CommandError.failed("Could not terminate the agent: \(String(cString: strerror(errno)))") }
        try await Task.detached(priority: .utility) {
            let deadline = Date().addingTimeInterval(5)
            while kill(session.pid, 0) == 0 && Date() < deadline { try await Task.sleep(nanoseconds: 50_000_000) }
            guard kill(session.pid, 0) != 0 else { throw CommandError.failed("The agent has not exited. Its terminal was left untouched.") }
            guard let tty = TerminalCommands.validTTY(session.tty) else { return }
            let descriptor = open(tty, O_WRONLY | O_NOCTTY | O_NONBLOCK)
            guard descriptor >= 0 else { return }
            defer { close(descriptor) }
            let reset = "\u{1b}[?1000l\u{1b}[?1002l\u{1b}[?1003l\u{1b}[?1004l\u{1b}[?1006l\u{1b}[?1015l\u{1b}[?1049l\u{1b}[?2004l\u{1b}[<u\u{1b}[>4;0m"
            reset.withCString { _ = write(descriptor, $0, strlen($0)) }
            _ = tcflush(descriptor, TCIFLUSH)
        }.value
    }
}
