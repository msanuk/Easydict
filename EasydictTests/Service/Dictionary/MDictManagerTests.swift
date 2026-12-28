//
//  MDictManagerTests.swift
//  EasydictTests
//
//  Created by Kuroda Kayn on 2026/05/01.
//  Copyright © 2026 izual. All rights reserved.
//

@testable import Easydict
import Foundation
import Testing

@Suite("MDict grant lifecycle", .tags(.unit))
struct MDictManagerTests {
    @Test("Replacing the MDX invalidates old grants even when the path is reused")
    func replacement() throws {
        let html = #"<img src="photo.png">"#
        try MDictReaderTests.withDictionary([("word", html)], files: ["photo.png": "a"]) { url, _ in
            let root = url.deletingLastPathComponent()
            let access = try #require(MDictResourceAccess(mdxURL: url, selection: [root]))
            let original = try MDictDictionary(mdxURL: url, resourceAccess: access)
            #expect(try original.lookup("word")?.contains("data:image/png;") == true)
            try MDictReaderTests.dictionaryData([("word", html)]).write(to: url, options: .atomic)
            let replacement = try MDictDictionary(mdxURL: url, resourceAccess: access)
            #expect(try replacement.lookup("word") == html)
            let renewed = try #require(access.renewed(for: url))
            let authorized = try MDictDictionary(mdxURL: url, resourceAccess: renewed)
            #expect(try authorized.lookup("word")?.contains("data:image/png;") == true)
        }
    }

    @MainActor
    @Test("Disabling unloads a dictionary, enabling reloads it, and removal clears its cached metadata")
    func unloading() async throws {
        let manager = MDictManager.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("Fixture.mdx")
        try MDictReaderTests.dictionaryData([("word", "definition")]).write(to: url)

        try manager.importDictionary(mdxURL: url)
        let record = try #require(manager.records.first { $0.mdxPath == url.path })
        defer { manager.removeDictionary(record) }
        let isLoaded = { manager.loadedDictionaries.contains { $0.mdxURL.path == url.path } }
        #expect(isLoaded())

        manager.setEnabled(false, for: record)
        #expect(!isLoaded())
        manager.setEnabled(true, for: record)
        let reloaded = await manager.dictionariesForLookup().first { $0.mdxURL.path == url.path }
        #expect(try reloaded?.lookup("word") == "definition")
        #expect(MDictMetadataCache.shared.load(for: url) != nil)

        manager.removeDictionary(record)
        #expect(!isLoaded())
        #expect(MDictMetadataCache.shared.load(for: url) == nil)
    }
}
