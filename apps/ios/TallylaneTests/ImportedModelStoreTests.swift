#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class ImportedModelStoreTests: XCTestCase {
    private var directory = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
      directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
      try? FileManager.default.removeItem(at: directory)
    }

    func testImportsAFileAndRecordsItsDigest() throws {
      let source = directory.appending(path: "Qwen2.5-1.5B.gguf")
      try Data("GGUFmodel-bytes".utf8).write(to: source)
      let store = ImportedModelStore(directory: directory.appending(path: "Models"))

      let imported = try store.importModel(from: source)

      XCTAssertEqual(imported.name, "Qwen2.5-1.5B")
      XCTAssertEqual(imported.byteCount, 15)
      XCTAssertEqual(imported.sha256.count, 64)
      XCTAssertEqual(store.current(), imported)
      XCTAssertTrue(
        FileManager.default.fileExists(
          atPath: directory.appending(path: "Models/\(imported.fileName)").path
        )
      )
    }

    func testRejectsAnEmptyFile() throws {
      let source = directory.appending(path: "empty.gguf")
      try Data().write(to: source)
      XCTAssertThrowsError(try ImportedModelStore(directory: directory).importModel(from: source)) {
        XCTAssertEqual($0 as? ImportedModelError, .invalidSize)
      }
    }

    func testRejectsAFileWithoutTheGGUFMagic() throws {
      let source = directory.appending(path: "not-a-model.gguf")
      try Data("plain text".utf8).write(to: source)
      XCTAssertThrowsError(try ImportedModelStore(directory: directory).importModel(from: source)) {
        XCTAssertEqual($0 as? ImportedModelError, .notGGUF)
      }
    }

    func testRemovesTheImportedFile() throws {
      let source = directory.appending(path: "model.gguf")
      try Data("GGUFmodel".utf8).write(to: source)
      let store = ImportedModelStore(directory: directory)
      let imported = try store.importModel(from: source)

      try store.remove()

      XCTAssertNil(store.current())
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: directory.appending(path: imported.fileName).path)
      )
    }
  }

#endif
