import Foundation
@testable
import Rat
import SwiftData
import Testing

struct ModelContainerFactoryTests {

    // MARK: - Properties

    // MARK: Private properties

    private var storeURL: URL { FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).store") }

    // MARK: - Methods

    @Test
    func make_returnsContainer_whenStoreIsValid() throws {
        let url = storeURL
        defer { removeStoreFiles(at: url) }

        let schema = Schema([ProgramEntity.self])
        let configuration = ModelConfiguration(schema: schema, url: url)

        _ = try ModelContainerFactory.makeModelContainer(schema: schema, configuration: configuration)
    }

    @Test
    func make_throwsForCorruptedStoreAndPreservesStoreFiles() throws {
        let url = storeURL
        defer { removeStoreFiles(at: url) }

        let storeFiles = [
            (url, Data("Not a valid SQLite store.".utf8)),
            (URL(fileURLWithPath: url.path + "-wal"), Data("Keep this WAL file.".utf8)),
            (URL(fileURLWithPath: url.path + "-shm"), Data("Keep this SHM file.".utf8))
        ]
        for (fileURL, contents) in storeFiles {
            try contents.write(to: fileURL)
        }

        let schema = Schema([ProgramEntity.self])
        let configuration = ModelConfiguration(schema: schema, url: url)

        var didThrow = false
        do {
            _ = try ModelContainerFactory.makeModelContainer(schema: schema, configuration: configuration)
        } catch {
            didThrow = true
        }

        let preservedStoreFiles = try storeFiles.allSatisfy { try Data(contentsOf: $0.0) == $0.1 }
        #expect(
            didThrow
                && preservedStoreFiles,
            "A failed open preserves the existing store and SQLite sidecars."
        )
    }

    // MARK: Private methods

    private func removeStoreFiles(at url: URL) {
        for suffix in [
            "",
            "-shm",
            "-wal"
        ] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

}
