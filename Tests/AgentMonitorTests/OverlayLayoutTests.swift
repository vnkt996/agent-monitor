import XCTest
@testable import AgentMonitor

final class OverlayLayoutTests: XCTestCase {
    func testSmallNegativeScreenTakesPrecedenceOverMinimum() {
        let screen = NSRect(x: -400, y: -200, width: 300, height: 400)
        XCTAssertEqual(OverlayLayout.fitted(NSRect(x: 2000, y: 0, width: 900, height: 900), to: [screen]), screen)
    }
    func testManualDimensionsRemainUnchangedWhenTheyFit() {
        let frame = NSRect(x: 50, y: 80, width: 600, height: 650)
        XCTAssertEqual(OverlayLayout.fitted(frame, to: [NSRect(x: 0, y: 0, width: 1200, height: 900)]), frame)
    }
}
