import Foundation

struct ForkController {
    var scripts = AppleScriptRunner()
    func fork(_ session: AgentSession) async throws -> String {
        guard session.source.isLocal, session.workingDirectory.hasPrefix("/") else { throw CommandError.failed("Only local chats with an absolute directory can be forked.") }
        let id = session.identityVerified ? session.providerSessionID : nil
        let args: [String]
        if session.provider == .codex { args = ["codex", "fork"] + (id.map { [$0] } ?? ["--last"]) }
        else { args = ["claude"] + (id.map { ["--resume", $0] } ?? ["--continue"]) + ["--fork-session"] }
        return try await launch(directory: session.workingDirectory, arguments: args, preferITerm: session.terminalHost == .iterm2)
    }
    func launch(directory: String, arguments: [String], preferITerm: Bool) async throws -> String {
        let command = TerminalCommands.inDirectory(directory, arguments: arguments)
        if preferITerm {
            let script = """
            on run argv
                tell application "iTerm2"
                    set w to create window with default profile
                    tell current session of w
                        write text (item 1 of argv)
                        return tty
                    end tell
                end tell
            end run
            """
            if let result = try? await scripts.run(script, arguments: [command]), result.exitCode == 0 { return result.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        let result = try await scripts.run("""
        on run argv
            tell application "Terminal"
                set t to do script (item 1 of argv)
                activate
                return tty of t
            end tell
        end run
        """, arguments: [command])
        guard result.exitCode == 0 else { throw CommandError.failed("Could not open the new terminal. Check Automation permission.") }
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
