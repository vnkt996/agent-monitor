import Foundation

/// Every value is data; never concatenate an unquoted directory or agent ID.
enum TerminalCommands {
    static func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    static func inDirectory(_ directory: String, arguments: [String]) -> String {
        "cd -- \(quote(directory)) && \(arguments.map(quote).joined(separator: " "))"
    }
    static func validTTY(_ tty: String) -> String? {
        let name = tty.hasPrefix("/dev/") ? String(tty.dropFirst(5)) : tty
        guard name.range(of: "\\Attys[0-9]{3,}\\z", options: .regularExpression) != nil else { return nil }
        return "/dev/" + name
    }
}
