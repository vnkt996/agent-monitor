import AppKit

struct FocusController {
    var scripts = AppleScriptRunner()
    func activate(_ session: AgentSession) async throws {
        if case .ssh(let alias) = session.source {
            guard let url = RemoteHost(alias: alias).projectURL(path: session.workingDirectory) else { throw CommandError.failed("Invalid remote project path.") }
            await MainActor.run { _ = NSWorkspace.shared.open(url) }
            return
        }
        if let tty = TerminalCommands.validTTY(session.tty), [.iterm2, .terminal].contains(session.terminalHost) {
            let script = session.terminalHost == .iterm2 ? Self.iterm : Self.terminal
            if let result = try? await scripts.run(script, arguments: [tty]), result.exitCode == 0 { return }
        }
        guard let bundle = session.terminalHost.bundleIdentifier else { throw CommandError.failed("The owning terminal could not be identified.") }
        try await MainActor.run {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { throw CommandError.failed("The terminal application is no longer running.") }
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }
    private static let iterm = """
    on run argv
        tell application "iTerm2"
            repeat with w in windows
                repeat with t in tabs of w
                    repeat with s in sessions of t
                        if tty of s is item 1 of argv then
                            select s
                            select t
                            select w
                            activate
                            return
                        end if
                    end repeat
                end repeat
            end repeat
        end tell
        error "TTY not found"
    end run
    """
    private static let terminal = """
    on run argv
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    if tty of t is item 1 of argv then
                        set selected tab of w to t
                        set index of w to 1
                        activate
                        return
                    end if
                end repeat
            end repeat
        end tell
        error "TTY not found"
    end run
    """
}
