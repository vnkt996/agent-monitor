import XCTest
@testable import AgentMonitor

final class ClaudeModelTests: XCTestCase {
    func testModelsPreserveUnknownAndDoNotInventAliasVersion() {
        XCTAssertEqual(ClaudeModelPolicy.normalize("claude-opus-4-5-20251101"), "Opus 4.5")
        XCTAssertEqual(ClaudeModelPolicy.normalize("claude-3-5-sonnet-20241022"), "Sonnet 3.5")
        XCTAssertEqual(ClaudeModelPolicy.normalize("opus"), "Opus")
        XCTAssertEqual(ClaudeModelPolicy.normalize("future-model"), "future-model")
    }
    func testOnlyRecognizedModelBannersAreEvidence() {
        XCTAssertEqual(ClaudeModelPolicy.recognizedBanner("Opus 4.5 · Claude Max"), "Opus 4.5")
        XCTAssertEqual(ClaudeModelPolicy.recognizedBanner("Switched to Sonnet 4.5"), "Sonnet 4.5")
        XCTAssertNil(ClaudeModelPolicy.recognizedBanner("Please compare Opus 4.5 with Sonnet"))
        XCTAssertNil(ClaudeModelPolicy.recognizedBanner("GPT-5 high · ~/work · Build"))
    }
    func testStructuredHeaderAndTerminalRecordBoundaries() {
        XCTAssertEqual(TerminalSessionLoader.header("GPT-5.6-Sol high · ~/workspace/project · Build monitor"), TerminalHeader(model: "GPT-5.6-Sol", effort: "high", task: "Build monitor"))
        XCTAssertNil(TerminalSessionLoader.header("We talked about models · yesterday · today"))
        let records = TerminalSessionLoader.records("/dev/ttys001\u{1F}project\u{1F}true\u{1F}Opus 4.5 · Claude Max\u{1E}")
        XCTAssertEqual(records["/dev/ttys001"]?.selected, true)
        XCTAssertEqual(records["/dev/ttys001"]?.candidates.count, 1)
    }
}
