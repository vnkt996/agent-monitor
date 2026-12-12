import XCTest
@testable import AgentMonitor

final class SessionStatusReducerTests: XCTestCase {
    private func observation(_ generation: UInt64, _ activity: ProviderActivity?, active: Bool = false, identity: String? = "a", disconnected: Bool = false) -> ActivityObservation {
        ActivityObservation(processKey: "local:codex:1:100", providerIdentity: identity, generation: generation, observedAt: Date(timeIntervalSince1970: Double(generation)), providerActivity: activity, inferredActive: active, disconnected: disconnected)
    }
    func testCompletedBaselineAndIdleTimestampStaySilent() {
        var reducer = SessionStatusReducer()
        XCTAssertEqual(reducer.observe(observation(1, .completed("old"))).status, .ready)
        XCTAssertFalse(reducer.observe(observation(2, .completed("old"))).shouldChime)
        XCTAssertEqual(reducer.observe(observation(3, .ready, active: true)).status, .ready)
    }
    func testProviderAuthorityAndConfirmedCompletion() {
        var reducer = SessionStatusReducer()
        _ = reducer.observe(observation(1, .ready))
        XCTAssertEqual(reducer.observe(observation(2, .ready, active: true)).status, .ready)
        XCTAssertEqual(reducer.observe(observation(3, .inProgress)).status, .inProgress)
        let completion = reducer.observe(observation(4, .completed("response")))
        XCTAssertEqual(completion.status, .reviewRequested)
        XCTAssertTrue(completion.shouldChime)
        XCTAssertFalse(reducer.observe(observation(5, .completed("response"))).shouldChime)
        reducer.acknowledge(processKey: "local:codex:1:100")
        XCTAssertEqual(reducer.observe(observation(6, .ready)).status, .ready)
        XCTAssertEqual(reducer.observe(observation(7, .needsInput)).status, .needsInput)
        reducer.acknowledge(processKey: "local:codex:1:100")
        XCTAssertEqual(reducer.observe(observation(8, .needsInput)).status, .needsInput)
    }
    func testInferenceRequiresTwoFreshSamplesAndNeverChimes() {
        var reducer = SessionStatusReducer()
        _ = reducer.observe(observation(1, nil))
        XCTAssertEqual(reducer.observe(observation(2, nil, active: true)).status, .ready)
        XCTAssertEqual(reducer.observe(observation(2, nil, active: true)).status, .ready)
        XCTAssertEqual(reducer.observe(observation(3, nil, active: true)).status, .inProgress)
        XCTAssertEqual(reducer.observe(observation(4, nil)).status, .inProgress)
        let idle = reducer.observe(observation(5, nil))
        XCTAssertEqual(idle.status, .reviewRequested)
        XCTAssertFalse(idle.shouldChime)
    }
    func testNewExplicitCompletionBetweenPollsCanChime() {
        var reducer = SessionStatusReducer()
        _ = reducer.observe(observation(1, .completed("old")))
        let result = reducer.observe(observation(2, .completed("new")))
        XCTAssertTrue(result.shouldChime)
        XCTAssertEqual(result.status, .reviewRequested)
    }
    func testIdentityReplacementAndReconnectEstablishSilentBaselines() {
        var reducer = SessionStatusReducer()
        _ = reducer.observe(observation(1, .inProgress))
        let replacement = reducer.observe(observation(2, .completed("b-result"), identity: "b"))
        XCTAssertEqual(replacement.status, .ready)
        XCTAssertFalse(replacement.shouldChime)
        _ = reducer.observe(observation(3, .inProgress, identity: "b"))
        XCTAssertEqual(reducer.observe(observation(4, nil, identity: "b", disconnected: true)).status, .disconnected)
        let reconnect = reducer.observe(observation(5, .completed("remote-result"), identity: "b"))
        XCTAssertEqual(reconnect.status, .ready)
        XCTAssertFalse(reconnect.shouldChime)
    }
    func testCacheBoundary() {
        let start = Date(timeIntervalSince1970: 100)
        XCTAssertEqual(CacheEstimate(lastActivityAt: nil, now: start).label, "Cache unknown")
        XCTAssertEqual(CacheEstimate(lastActivityAt: start, now: start).label, "Cache ~5:00")
        XCTAssertEqual(CacheEstimate(lastActivityAt: start, now: start.addingTimeInterval(300)).label, "Cache cold")
    }
}
