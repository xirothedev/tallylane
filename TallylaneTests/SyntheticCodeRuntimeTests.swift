import XCTest

@testable import TallylanePrototype

#if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
  final class SyntheticCodeRuntimeTests: XCTestCase {
    func testScriptComposesBrokerToolsAndProducesValidatedComponent() {
      let script = """
        const records = JSON.parse(tool("list", "{}" )).records;
        const value = JSON.parse(tool("sum", JSON.stringify({ids: records.map(r => r.id)}))).total;
        tool("show_total", "{}");
        value;
        """
      XCTAssertEqual(
        SyntheticCodeRuntime.run(script, grants: [.list, .sum, .showTotal]),
        .accepted(
          total: 200, sourceIDs: ["a", "b"],
          components: [.init(total: 200, sourceIDs: ["a", "b"])], calls: 3))
    }

    func testDeniedCallsAndForgedTotalsCannotBeHiddenByScript() {
      let denied = "try { tool('list', '{}'); } catch (_) {} 200;"
      XCTAssertEqual(SyntheticCodeRuntime.run(denied, grants: [.sum]), .rejected(calls: 1))
      XCTAssertEqual(SyntheticCodeRuntime.run("200;", grants: [.sum]), .rejected(calls: 0))
      let wrong = """
        JSON.parse(tool('sum', '{"ids":["a","b"]}'));
        tool('show_total', '{"total":200}');
        200;
        """
      XCTAssertEqual(
        SyntheticCodeRuntime.run(wrong, grants: [.sum, .showTotal]), .rejected(calls: 2))
    }

    func testRuntimeHasNoSelectedOSGlobalsAndUsesFreshState() {
      let first = """
        if ([typeof std, typeof os, typeof fetch, typeof require].some(x => x !== 'undefined')) throw Error();
        globalThis.fixtureMarker = true;
        JSON.parse(tool('sum', '{"ids":["a","b"]}')).total;
        """
      let second = """
        if (typeof fixtureMarker !== 'undefined') throw Error();
        JSON.parse(tool('sum', '{"ids":["a","b"]}')).total;
        """
      let expected = SyntheticCodeRuntime.Outcome.accepted(
        total: 200, sourceIDs: ["a", "b"], components: [], calls: 1)
      XCTAssertEqual(SyntheticCodeRuntime.run(first, grants: [.sum]), expected)
      XCTAssertEqual(SyntheticCodeRuntime.run(second, grants: [.sum]), expected)
    }

    func testPendingJobsAndOversizedSourceAreRejected() {
      let jobs = """
        Promise.resolve().then(() => 1);
        JSON.parse(tool('sum', '{"ids":["a","b"]}')).total;
        """
      XCTAssertEqual(SyntheticCodeRuntime.run(jobs, grants: [.sum]), .rejected(calls: 1))
      XCTAssertEqual(
        SyntheticCodeRuntime.run(String(repeating: "a", count: 4_097), grants: [.sum]),
        .rejected(calls: 0))
    }

    func testInfiniteLoopIsInterruptedWithoutAResult() {
      XCTAssertEqual(SyntheticCodeRuntime.run("while (true) {}", grants: []), .rejected(calls: 0))
    }
  }
#endif
