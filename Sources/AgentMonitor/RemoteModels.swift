import Foundation

struct RemoteHost: Identifiable, Codable, Equatable, Sendable {
    var alias: String
    var enabled = true
    var id: String { alias }
    var isValid: Bool {
        !alias.isEmpty && alias.count <= 255 && !alias.hasPrefix("-") && alias.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.@")).contains($0) }
    }
    func projectURL(path: String) -> URL? {
        guard isValid, path.hasPrefix("/") else { return nil }
        var components = URLComponents()
        components.scheme = "vscode-remote"
        components.host = "ssh-remote+" + alias
        components.path = path
        return components.url
    }
}

enum SessionViewMode: String, Codable, CaseIterable, Sendable {
    case recent, folders, started, lastUsed, projects, recentlyClosed
    var title: String {
        switch self { case .recent: return "Recent"; case .folders: return "Folders"; case .started: return "Started"; case .lastUsed: return "Last used"; case .projects: return "Projects"; case .recentlyClosed: return "Recently closed" }
    }
    var symbol: String {
        switch self { case .recent: return "clock.arrow.circlepath"; case .folders: return "folder"; case .started: return "calendar"; case .lastUsed: return "cursorarrow.click"; case .projects: return "externaldrive"; case .recentlyClosed: return "clock.badge.xmark" }
    }
}
