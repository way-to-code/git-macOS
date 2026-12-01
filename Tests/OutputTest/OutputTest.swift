//
//  OutputTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class OutputTest: XCTestCase {
    
    /// A repository with two commits, the tag `v1`, the stashes `older` and `newer`, and a changed file
    private var path: String!
    private var repository: GitRepository!
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try write("first", to: "a.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "first")
        try write("second", to: "a.txt")
        try git("commit", "-q", "-am", "second")
        try git("tag", "v1")
        try write("older", to: "a.txt")
        try git("stash", "push", "-q", "-m", "older")
        try write("newer", to: "a.txt")
        try git("stash", "push", "-q", "-m", "newer")
        try write("changed", to: "a.txt")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    // MARK: - Warning
    func testLogIsReadBesideWarning() throws {
        let head = try git("rev-parse", "HEAD")
        try makeGitWarn()
        
        XCTAssert(try repository.listLogRecords().records.first?.hash == head,
                  "The first record must have its hash, not the warning")
    }
    
    func testStatusIsReadBesideWarning() throws {
        try makeGitWarn()
        
        XCTAssert(try repository.listStatus().files.map { $0.path } == ["a.txt"],
                  "The changed file must be read as it is")
    }
    
    func testReferencesAreReadBesideWarning() throws {
        let branch = try git("symbolic-ref", "HEAD")
        try makeGitWarn()
        
        XCTAssert(try repository.listReferences().currentReference?.path == branch,
                  "The first reference must not be left out")
    }
    
    func testStashesAreReadBesideWarning() throws {
        try makeGitWarn()
        
        XCTAssert(try repository.listStashRecords().records.count == 2, "The first stash must not be left out")
    }
    
    func testStashIsDroppedByItsIndexBesideWarning() throws {
        try makeGitWarn()
        let older = try XCTUnwrap(try repository.listStashRecords().records.last)
        
        try repository.stashDrop(record: older)
        
        XCTAssert(try git("stash", "list", "--format=%s").hasSuffix("newer"), "The other stash must stay")
    }
    
    func testTagsAreReadBesideWarning() throws {
        try makeGitWarn()
        
        XCTAssert(try repository.listTags().records.map { $0.tag } == ["v1"], "The warning must not be read as a tag")
    }
    
    // MARK: - Failure
    func testLogFailsWhenGitFails() throws {
        try makeGitFail()
        
        XCTAssertThrowsError(try repository.listLogRecords(), "A log that can not be read must not be an empty one")
    }
    
    func testStatusFailsWhenGitFails() throws {
        try makeGitFail()
        
        XCTAssertThrowsError(try repository.listStatus(), "A status that can not be read must not be an empty one")
    }
    
    func testReferencesFailWhenGitFails() throws {
        try makeGitFail()
        
        XCTAssertThrowsError(try repository.listReferences(),
                             "References that can not be read must not be an empty list")
    }
    
    func testStashesFailWhenGitFails() throws {
        try makeGitFail()
        
        XCTAssertThrowsError(try repository.listStashRecords(),
                             "Stashes that can not be read must not be an empty list")
    }
    
    // MARK: - Nothing to read
    func testLogOfBranchWithoutCommitsIsEmpty() throws {
        try git("checkout", "-q", "--orphan", "empty")
        
        XCTAssert(try repository.listLogRecords().records.isEmpty,
                  "A branch without commits must have an empty log, not an error")
    }
    
    func testLogOfReferenceThatDoesNotExistIsEmpty() throws {
        let options = GitLogOptions()
        options.includedReferences = ["missing"]
        
        XCTAssert(try repository.listLogRecords(options: options).records.isEmpty,
                  "A reference that does not exist must have an empty log, not an error")
    }
    
    func testComparisonWithBranchThatIsNotOnRemoteIsEmpty() throws {
        try git("remote", "add", "origin", "\(path!)/nowhere.git")
        let remote = try XCTUnwrap(try repository.listRemotes().remotes.first)
        
        let records = try repository.retrieveLogRecordsComparison(options: .pending(for: repository, in: remote))
        
        XCTAssert(records.records.isEmpty,
                  "A branch that is not on the remote must compare to an empty list, not to an error")
    }
    
    func testReferencesAreReadBesideReferenceToTree() throws {
        try git("update-ref", "refs/tags/tree", try git("write-tree"))
        
        XCTAssertNoThrow(try repository.listReferences(), "A reference that has no date must not fail the others")
    }
}

// MARK: - Repository
private extension OutputTest {
    
    /// Makes git write a warning into its error output with every command. A git that writes none skips the test
    func makeGitWarn() throws {
        try git("config", "core.fsyncObjectFiles", "true")
        _ = try repository.listTags()
        
        try XCTSkipUnless(repository.lastCommand?.output.contains("warning:") == true,
                          "git writes no warning about the setting")
    }
    
    /// Makes git fail with every command, as it does when it refuses to work in a repository
    func makeGitFail() throws {
        let configPath = "\(path!)/.git/config"
        let config = try String(contentsOfFile: configPath, encoding: .utf8)
        
        try (config + "[broken\n").write(toFile: configPath, atomically: true, encoding: .utf8)
    }
    
    func write(_ text: String, to name: String) throws {
        try text.write(toFile: "\(path!)/\(name)", atomically: true, encoding: .utf8)
    }
    
    /// Runs git and returns what it wrote, trimmed
    @discardableResult
    func git(_ arguments: String...) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: path)
        process.standardOutput = pipe
        process.standardError = Pipe()
        
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        
        XCTAssert(process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
        
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
