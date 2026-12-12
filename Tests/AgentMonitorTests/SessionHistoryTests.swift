import XCTest
@testable import AgentMonitor

final class SessionHistoryTests: XCTestCase {
    func testTwoSourceFreshAbsencesAndReappearance() {
        let name = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date(timeIntervalSince1970: 100)
        let history = SessionHistory(defaults: defaults, now: now)
        var row = AgentSession(provider: .codex, pid: 1, processStartTime: now, tty: "ttys001", workingDirectory: "/tmp/p")
        row.identityVerified = true; row.providerSessionID = "exact"
        func observe(_ generation: UInt64, _ rows: [AgentSession]) {
            history.observe(SourceObservation(source: .local, generation: generation, observedAt: now.addingTimeInterval(Double(generation)), sessions: rows))
        }
        observe(1, [row]); observe(2, [])
        XCTAssertTrue(history.entries.isEmpty)
        observe(2, []) // Cached snapshot cannot confirm closure.
        XCTAssertTrue(history.entries.isEmpty)
        observe(3, [row]); observe(4, []); observe(5, [])
        XCTAssertEqual(history.entries.count, 1)
        XCTAssertEqual(history.entries.first?.closedAt, now.addingTimeInterval(4))
        XCTAssertTrue(history.entries.first?.canResume == true)
        observe(6, [row])
        XCTAssertTrue(history.entries.isEmpty)
    }
    func testHostPauseAndMinimalSerialization() {
        let name = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date(timeIntervalSince1970: 100)
        let history = SessionHistory(defaults: defaults, now: now)
        var row = AgentSession(source: .ssh("work"), provider: .codex, pid: 1, processStartTime: now, tty: "pts/1", workingDirectory: "/tmp/p")
        row.workSummary = "secret summary"; row.originalPurpose = "secret origin"; row.recentRequests = ["secret request"]
        history.observe(SourceObservation(source: row.source, generation: 1, observedAt: now, sessions: [row]))
        history.stopMonitoring(source: row.source)
        history.observe(SourceObservation(source: row.source, generation: 2, observedAt: now, sessions: []))
        history.observe(SourceObservation(source: row.source, generation: 3, observedAt: now, sessions: []))
        XCTAssertTrue(history.entries.isEmpty)
        history.observe(SourceObservation(source: row.source, generation: 4, observedAt: now, sessions: [row]))
        history.observe(SourceObservation(source: row.source, generation: 5, observedAt: now, sessions: []))
        history.observe(SourceObservation(source: row.source, generation: 6, observedAt: now, sessions: []))
        let text = String(data: defaults.data(forKey: "recentlyClosedChats")!, encoding: .utf8)!
        XCTAssertFalse(text.contains("secret"))
        XCTAssertFalse(text.contains("recentRequests"))
        XCTAssertFalse(history.entries[0].canResume)
        history.prune(now: now.addingTimeInterval(30 * 24 * 60 * 60))
        XCTAssertTrue(history.entries.isEmpty)
    }
    func testLateExactIdentityIsEnrichmentNotClosure() {
        let name = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date(timeIntervalSince1970: 100)
        let history = SessionHistory(defaults: defaults, now: now)
        var row = AgentSession(provider: .codex, pid: 1, processStartTime: now, tty: "ttys001", workingDirectory: "/tmp/p")
        history.observe(SourceObservation(source: .local, generation: 1, observedAt: now, sessions: [row]))
        row.providerSessionID = "exact"; row.identityVerified = true
        history.observe(SourceObservation(source: .local, generation: 2, observedAt: now, sessions: [row]))
        history.observe(SourceObservation(source: .local, generation: 3, observedAt: now, sessions: [row]))
        XCTAssertTrue(history.entries.isEmpty)
    }
    func testResumeQuotesEveryArgumentWithoutFallback() {
        let chat = ClosedChat(id: "id", title: "title", provider: .codex, providerSessionID: "a'b", source: .local, folderID: nil, workingDirectory: "/tmp/a b;$(cmd)", model: nil, effort: nil, terminalHost: .terminal, closedAt: Date())
        XCTAssertEqual(chat.exactResumeCommand, "cd '/tmp/a b;$(cmd)' && 'codex' 'resume' 'a'\\''b'")
        var unknown = chat; unknown.providerSessionID = nil
        XCTAssertNil(unknown.exactResumeCommand)
    }
}
