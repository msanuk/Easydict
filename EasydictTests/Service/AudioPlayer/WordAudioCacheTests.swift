//
//  WordAudioCacheTests.swift
//  EasydictTests
//
//  Created by msanuk on 2026/12/28.
//  Copyright © 2026 izual. All rights reserved.
//

@testable import Easydict
import Foundation
import Testing

@Suite("Pronunciation cache", .tags(.unit))
struct WordAudioCacheTests {
    // MARK: Internal

    @Test("Trimming removes the oldest files only until the cache fits")
    func trimming() throws {
        try withCache { directory in
            WordAudioCache.trim(directory: directory, limit: 30)
            let untouched = try names(in: directory)
            #expect(untouched == ["0.mp3", "1.mp3", "2.mp3", "folder"])
            WordAudioCache.trim(directory: directory, limit: 20)
            let trimmed = try names(in: directory)
            #expect(trimmed == ["1.mp3", "2.mp3", "folder"])
        }
    }

    @Test("Trimming leaves a linked directory untouched")
    func linkedDirectory() throws {
        try withCache { directory in
            let link = directory.deletingLastPathComponent().appendingPathComponent("link", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
            WordAudioCache.trim(directory: link, limit: 0)
            let remaining = try names(in: directory)
            #expect(remaining == ["0.mp3", "1.mp3", "2.mp3", "folder"])
        }
    }

    // MARK: Private

    /// Three 10-byte files, oldest first, next to a folder that is never a cache entry.
    private func withCache(_ check: (URL) throws -> ()) throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let directory = root.appendingPathComponent("audio", isDirectory: true)
        try manager.createDirectory(
            at: directory.appendingPathComponent("folder", isDirectory: true),
            withIntermediateDirectories: true
        )
        defer { try? manager.removeItem(at: root) }
        for index in 0 ..< 3 {
            let url = directory.appendingPathComponent("\(index).mp3")
            try Data(count: 10).write(to: url)
            let date = Date(timeIntervalSince1970: TimeInterval(index))
            try manager.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
        try check(directory)
    }

    private func names(in directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }
}
