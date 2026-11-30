//
//  LogRangeTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class LogRangeTest: XCTestCase {

    /// A repository with a branch merged into the main one:
    ///
    ///     initial ── main 1 ── merge ── main 2      (HEAD)
    ///        │   \                 /
    ///        │    feature 1 ── feature 2            (feature)
    ///     (target)
    private var path: String!
    private var repository: GitRepository!

    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()

        try git("init", "-q")
        try commit("initial")
        try git("branch", "target")
        try git("checkout", "-q", "-b", "feature")
        try commit("feature 1")
        try commit("feature 2")
        try git("checkout", "-q", "-")
        try commit("main 1")
        try git("merge", "-q", "--no-ff", "-m", "merge", "feature")
        try commit("main 2")

        repository = try GitRepository(atPath: path)
    }

    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }

    func testRangeFollowsAllParents() throws {
        let options = GitLogOptions()
        options.includedReferences = ["HEAD"]
        options.excludedReferences = ["target"]

        let subjects = try repository.listLogRecords(options: options).records.map { $0.subject }

        XCTAssert(Set(subjects) == ["main 2", "merge", "main 1", "feature 2", "feature 1"], "The range must list every commit not in the excluded reference")
    }

    func testRangeFollowsFirstParent() throws {
        let options = GitLogOptions()
        options.includedReferences = ["HEAD"]
        options.excludedReferences = ["target"]
        options.firstParent = true

        let subjects = try repository.listLogRecords(options: options).records.map { $0.subject }

        XCTAssert(subjects == ["main 2", "merge", "main 1"], "The range must list only the commits of the first parents")
    }

    func testCommitsBroughtByMerge() throws {
        let options = GitLogOptions()
        options.includedReferences = ["HEAD"]
        options.firstParent = true
        options.limit = 2

        let merge = try XCTUnwrap(repository.listLogRecords(options: options).records.last)
        let parents = merge.parentHashes.split(separator: " ").map(String.init)
        XCTAssert(merge.subject == "merge" && parents.count == 2, "The merge must have two parents")

        let mergedOptions = GitLogOptions()
        mergedOptions.includedReferences = [parents[1]]
        mergedOptions.excludedReferences = [parents[0], "target"]

        let subjects = try repository.listLogRecords(options: mergedOptions).records.map { $0.subject }

        XCTAssert(subjects == ["feature 2", "feature 1"], "The range must list the commits the merge brings")
    }

    func testExcludedReferencesOnlyListHead() throws {
        let options = GitLogOptions()
        options.excludedReferences = ["feature"]
        options.firstParent = true

        let subjects = try repository.listLogRecords(options: options).records.map { $0.subject }

        XCTAssert(subjects == ["main 2", "merge", "main 1"], "Without included references the range must start at HEAD")
    }

    func testReferenceWithNameOfFile() throws {
        try "".write(toFile: "\(path!)/target", atomically: true, encoding: .utf8)

        let options = GitLogOptions()
        options.includedReferences = ["HEAD"]
        options.excludedReferences = ["target"]
        options.firstParent = true

        let subjects = try repository.listLogRecords(options: options).records.map { $0.subject }

        XCTAssert(subjects == ["main 2", "merge", "main 1"], "A reference must not be read as a file with the same name")
    }
}

// MARK: - Repository
private extension LogRangeTest {
    func commit(_ message: String) throws {
        try git("commit", "-q", "--allow-empty", "-m", message)
    }

    func git(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: path)

        try process.run()
        process.waitUntilExit()

        XCTAssert(process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
    }
}
