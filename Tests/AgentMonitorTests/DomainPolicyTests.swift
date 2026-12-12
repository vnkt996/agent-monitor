import XCTest
@testable import AgentMonitor

final class DomainPolicyTests: XCTestCase {
    private let birth = Date(timeIntervalSince1970: 100)
    private func session(pid: Int32 = 5, source: SessionSource = .local, tty: String = "ttys001") -> AgentSession {
        AgentSession(source: source, provider: .codex, pid: pid, processStartTime: birth, tty: tty, workingDirectory: "/tmp/project")
    }
    func testLocalProvisionalIdentitySeparatesTTYAndRemoteSource() {
        let a = session(), b = session(tty: "ttys002"), c = session(source: .ssh("work"))
        XCTAssertNotEqual(a.preferenceKey, b.preferenceKey)
        XCTAssertNotEqual(a.preferenceKey, c.preferenceKey)
        XCTAssertNotEqual(c.preferenceKey, session(source: .ssh("other")).preferenceKey)
    }
    func testLearnedIdentityOnlyBridgesKnownBirthMetadataGap() {
        var state = SessionIdentityState()
        var exact = session()
        exact.providerSessionID = "thread"; exact.identityVerified = true
        let key = state.resolve(exact)
        var gap = session()
        XCTAssertEqual(state.resolve(gap), key)
        gap.processStartTime = birth.addingTimeInterval(1)
        XCTAssertEqual(state.resolve(gap), gap.fallbackPreferenceKey)
        var unknown = exact; unknown.processStartTime = nil
        _ = state.resolve(unknown)
        unknown.providerSessionID = nil; unknown.identityVerified = false
        XCTAssertEqual(state.resolve(unknown), unknown.fallbackPreferenceKey)
    }
    func testHeuristicIdentityDoesNotAuthorizeExactActions() {
        var row = session(); row.providerSessionID = "guessed"
        XCTAssertNil(row.exactIdentity)
        let old = SessionActionSnapshot(row)
        row.processStartTime = birth.addingTimeInterval(1)
        XCTAssertFalse(old.matches(row))
    }
    func testProvisionalPreferencesMoveOnceAndClearingDoesNotResurrect() {
        let suite = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = SessionPreferences(defaults: defaults)
        preferences.setLabel("Manual", key: "customSessionNames", identity: "provisional")
        preferences.migrateProvisional(from: "provisional", to: "exact")
        XCTAssertEqual(preferences.label("customSessionNames", identity: "exact"), "Manual")
        XCTAssertNil(preferences.label("customSessionNames", identity: "provisional"))
        preferences.setLabel("", key: "customSessionNames", identity: "exact")
        preferences.migrateProvisional(from: "provisional", to: "exact")
        XCTAssertNil(preferences.label("customSessionNames", identity: "exact"))
        XCTAssertEqual(preferences.refreshInterval, 2)
        preferences.refreshInterval = 100
        XCTAssertEqual(preferences.refreshInterval, 60)
        XCTAssertNil(defaults.object(forKey: "didMigrateFromLLMMonitor"))
    }
    func testSearchUsesDisplayedOverridesAndOriginalPurpose() {
        var row = session()
        row.providerTitle = "hidden provider"; row.customName = "Morning work"
        row.model = "hidden-model"; row.customModel = "override"
        row.originalPurpose = "Réducing approval churn in exports"
        XCTAssertTrue(row.matches("APPROVAL export"))
        XCTAssertTrue(row.matches("reducing override"))
        XCTAssertFalse(row.matches("hidden-model"))
        XCTAssertFalse(row.matches("hidden provider"))
    }
    func testRemoteProjectURLPreservesPunctuationAndRejectsOptions() {
        let host = RemoteHost(alias: "work")
        let path = "/home/me/a # ? project"
        XCTAssertEqual(host.projectURL(path: path)?.path, path)
        XCTAssertNil(RemoteHost(alias: "-oProxyCommand=bad").projectURL(path: path))
        XCTAssertNil(host.projectURL(path: "relative"))
    }
    func testRecencyStableTiesAndStrictPromotion() {
        let a = session(pid: 1), b = session(pid: 2, tty: "ttys002")
        XCTAssertEqual(RecencyOrdering.sorted([a,b], timestamps: [:]).map(\.pid), [1,2])
        let stamp = Date(timeIntervalSince1970: 10)
        let promoted = RecencyOrdering.promotionTime(now: stamp, initialized: [stamp])
        XCTAssertGreaterThan(promoted, stamp)
        XCTAssertEqual(RecencyOrdering.sorted([a,b], timestamps: [b.preferenceKey: promoted]).first?.pid, 2)
    }
}
