#if canImport(XCTest)
  import XCTest

  @MainActor
  func assertThrowsErrorAsync<T>(
    _ expression: @autoclosure () async throws -> T, file: StaticString = #filePath,
    line: UInt = #line, _ handler: (any Error) -> Void = { _ in }
  ) async {
    do {
      _ = try await expression()
      XCTFail("Expected an error", file: file, line: line)
    } catch {
      handler(error)
    }
  }

  @MainActor
  func assertNoThrowAsync<T>(
    _ expression: @autoclosure () async throws -> T, file: StaticString = #filePath,
    line: UInt = #line
  ) async {
    do {
      _ = try await expression()
    } catch {
      XCTFail("Unexpected error: \(error)", file: file, line: line)
    }
  }
#endif
