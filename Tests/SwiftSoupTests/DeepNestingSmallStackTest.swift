import Foundation
import XCTest
@testable import SwiftSoup

final class DeepNestingSmallStackTest: XCTestCase {
    private func deepHTML(depth: Int) -> String {
        String(repeating: "<span>", count: depth) + "<p>x</p>"
            + String(repeating: "</span>", count: depth)
    }

    private func runOnSmallStack(
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: @escaping @Sendable () throws -> Void
    ) {
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            defer { done.signal() }
            do {
                try operation()
            } catch {
                XCTFail("Small-stack operation failed: \(error)", file: file, line: line)
            }
        }
        thread.stackSize = 512 * 1024
        thread.start()
        XCTAssertEqual(done.wait(timeout: .now() + 60), .success, file: file, line: line)
    }

    private func checkDeepNesting(depth: Int) throws {
        let source = deepHTML(depth: depth)
        nonisolated(unsafe) var parsed: Document?
        runOnSmallStack { parsed = try SwiftSoup.parse(source) }
        nonisolated(unsafe) let document = try XCTUnwrap(parsed)
        document.outputSettings().prettyPrint(pretty: false)
        nonisolated(unsafe) let leaf = try XCTUnwrap(document.select("p").first())
        nonisolated(unsafe) let outermost = try XCTUnwrap(document.body()?.children().first())
        nonisolated(unsafe) var parentCount = 0
        nonisolated(unsafe) var hasText = false
        nonisolated(unsafe) var html = ""
        runOnSmallStack {
            try leaf.attr("data-x", "1")
            parentCount = leaf.parents().size()
            hasText = outermost.hasText()
            html = try document.body()?.html() ?? ""
        }
        XCTAssertEqual(parentCount, depth + 2, "parents() counts every span plus html and body")
        XCTAssertTrue(hasText, "hasText() finds the text in the innermost paragraph")
        XCTAssertTrue(html.contains("<p data-x=\"1\">x</p>"), "html() shows the mutated leaf")
    }

    func testDeepNestingOnSmallStack4096() throws {
        try checkDeepNesting(depth: 4_096)
    }

    func testDeepNestingOnSmallStack16384() throws {
        try checkDeepNesting(depth: 16_384)
    }

    func testDeepNestingOnSmallStack65536() throws {
        try checkDeepNesting(depth: 65_536)
    }
}
