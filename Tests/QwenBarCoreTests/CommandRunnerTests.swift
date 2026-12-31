import XCTest

@testable import QwenBarCore

final class CommandRunnerTests: XCTestCase {
    private let environment = ["PATH": "/usr/bin:/bin"]

    func testReadsOutputLargerThanAPipe() async {
        let script = "head -c 300000 /dev/zero | tr '\\0' a; head -c 200000 /dev/zero | tr '\\0' b >&2; exit 3"
        let result = await CommandRunner.run("/bin/sh", arguments: ["-c", script], environment: environment)
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.stdout, String(repeating: "a", count: 300_000))
        XCTAssertEqual(result.stderr, String(repeating: "b", count: 200_000))
    }

    func testDoesNotWaitForAChildLeftBehind() async {
        let started = Date()
        let result = await CommandRunner.run(
            "/bin/sh", arguments: ["-c", "sleep 20 & echo done"], environment: environment)
        XCTAssertEqual(result.stdout, "done\n")
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    func testReportsACommandThatCannotStart() async {
        let result = await CommandRunner.run("/nonexistent", arguments: [], environment: environment)
        XCTAssertEqual(result.code, -1)
        XCTAssertFalse(result.stderr.isEmpty)
    }

    func testCollectorKeepsTheEnd() throws {
        let collector = OutputCollector(limit: 4)
        try collector.pipe.fileHandleForWriting.write(contentsOf: Data("123456".utf8))
        try collector.pipe.fileHandleForWriting.close()
        XCTAssertEqual(collector.finish(), "3456")
    }
}
