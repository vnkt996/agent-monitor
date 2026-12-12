import Foundation

enum ClaudeModelPolicy {
    static func normalize(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let patterns = [#"^claude-(opus|sonnet|haiku)-(\d+)-(\d+)(?:-|$)"#, #"^claude-(\d+)-(\d+)-(opus|sonnet|haiku)(?:-|$)"#]
        for (index, pattern) in patterns.enumerated() {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) {
                let groups = (1...3).map { Range(match.range(at: $0), in: value).map { String(value[$0]) } ?? "" }
                return index == 0 ? "\(groups[0].capitalized) \(groups[1]).\(groups[2])" : "\(groups[2].capitalized) \(groups[0]).\(groups[1])"
            }
        }
        if ["opus", "sonnet", "haiku"].contains(value.lowercased()) { return value.capitalized }
        return value
    }

    static func recognizedBanner(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [#"^(Opus|Sonnet|Haiku)\s+(\d+(?:\.\d+)?)\s*·\s*Claude\b"#, #"(?i)^(?:model changed to|switched to|set model to)\s+(Opus|Sonnet|Haiku)\s+(\d+(?:\.\d+)?)\b"#]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)), let family = Range(match.range(at: 1), in: trimmed), let version = Range(match.range(at: 2), in: trimmed) { return "\(trimmed[family].capitalized) \(trimmed[version])" }
        }
        return nil
    }
}
