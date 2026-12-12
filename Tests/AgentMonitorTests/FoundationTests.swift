import XCTest
@testable import AgentMonitor

final class FoundationTests: XCTestCase {
    func testBundleIdentity() {
        XCTAssertEqual(AppConfiguration.bundleIdentifier, "com.saivenkat.agentmonitor")
    }
}
