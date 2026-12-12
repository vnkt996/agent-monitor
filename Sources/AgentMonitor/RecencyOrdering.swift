import Foundation

enum RecencyOrdering {
    static func sorted(_ sessions: [AgentSession], timestamps: [String: Date]) -> [AgentSession] {
        sessions.enumerated().sorted {
            let a = timestamps[$0.element.preferenceKey] ?? .distantPast
            let b = timestamps[$1.element.preferenceKey] ?? .distantPast
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
    }
    static func promotionTime(now: Date, initialized: [Date]) -> Date {
        guard let newest = initialized.max(), newest >= now else { return now }
        return newest.addingTimeInterval(0.001)
    }
}
