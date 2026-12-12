import XCTest
@testable import AgentMonitor

final class TerminalCommandsTests: XCTestCase {
    func testArgumentsRemainData() {
        XCTAssertEqual(TerminalCommands.quote("a'b;$(echo x)"), "'a'\\''b;$(echo x)'")
        XCTAssertEqual(TerminalCommands.inDirectory("/a b", arguments: ["codex", "fork", "a'b"]), "cd -- '/a b' && 'codex' 'fork' 'a'\\''b'")
    }
    func testOnlyValidatedMacTerminalDevices() {
        XCTAssertEqual(TerminalCommands.validTTY("ttys012"), "/dev/ttys012")
        XCTAssertEqual(TerminalCommands.validTTY("/dev/ttys012"), "/dev/ttys012")
        for bad in ["../ttys012", "ttys012;rm", "/dev/null", "ttys012\n"] { XCTAssertNil(TerminalCommands.validTTY(bad)) }
    }
}
