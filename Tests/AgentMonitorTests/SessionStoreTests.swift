import XCTest
@testable import AgentMonitor

final class SessionStoreTests: XCTestCase {
    @MainActor func testDisplayEditsDoNotReorderOrAcknowledge() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = SessionStore(defaults: defaults, startsAutomatically: false)
        let time = Date(timeIntervalSince1970: 100)
        let a = AgentSession(provider: .codex, pid: 10, processStartTime: time, tty: "ttys010", workingDirectory: "/a")
        let b = AgentSession(provider: .codex, pid: 11, processStartTime: time, tty: "ttys011", workingDirectory: "/b")
        store.ingest(SourceObservation(source: .local, generation: 1, observedAt: time, sessions: [a,b]))
        store.setLabels(store.sessions[1], name: "Manual", model: "Display model", effort: "high")
        XCTAssertEqual(store.sessions.map(\.pid), [10,11])
        XCTAssertEqual(store.sessions[1].displayedTitle, "Manual")
        XCTAssertNil(store.sessions[1].lastAccessedAt)
        XCTAssertEqual(store.sessions[1].status, .ready)
    }
    @MainActor func testProvisionalEditsMigrateOnlyToSameKnownProcess() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = SessionStore(defaults: defaults, startsAutomatically: false)
        let time = Date(timeIntervalSince1970: 100)
        var a = AgentSession(provider: .codex, pid: 10, processStartTime: time, tty: "ttys010", workingDirectory: "/a")
        store.ingest(SourceObservation(source: .local, generation: 1, observedAt: time, sessions: [a]))
        store.setLabels(store.sessions[0], name: "Saved")
        a.providerSessionID = "exact"; a.identityVerified = true
        store.ingest(SourceObservation(source: .local, generation: 2, observedAt: time, sessions: [a]))
        XCTAssertEqual(store.sessions[0].displayedTitle, "Saved")
        a.providerSessionID = nil; a.identityVerified = false
        store.ingest(SourceObservation(source: .local, generation: 3, observedAt: time, sessions: [a]))
        XCTAssertEqual(store.sessions[0].displayedTitle, "Saved")
        a.processStartTime = time.addingTimeInterval(5)
        store.ingest(SourceObservation(source: .local, generation: 4, observedAt: time, sessions: [a]))
        XCTAssertNotEqual(store.sessions[0].displayedTitle, "Saved")
    }
}
