//
//  OperationTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class OperationTest: XCTestCase {
    
    /// A repository where `a.txt` is changed in two ways:
    ///
    ///     initial ── main      (HEAD, a.txt = "main")
    ///         \
    ///          other           (a.txt = "other")
    private var path: String!
    private var repository: GitRepository!
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try write("a", to: "a.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "initial")
        try git("checkout", "-q", "-b", "other")
        try write("other", to: "a.txt")
        try git("commit", "-q", "-am", "other")
        try git("checkout", "-q", "-")
        try write("main", to: "a.txt")
        try git("commit", "-q", "-am", "main")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    func testNoOperation() throws {
        XCTAssert(try repository.operationStatus().operation == nil, "A repository at rest must have no operation in progress")
    }
    
    func testMerge() throws {
        let head = try git("rev-parse", "HEAD")
        try git("merge", "other", failing: true)
        
        try checkOperationAndAbort(.merge, head: head)
    }
    
    func testSquashMerge() throws {
        try git("checkout", "-q", "-b", "clean", "HEAD~1")
        try write("b", to: "b.txt")
        try git("add", "b.txt")
        try git("commit", "-q", "-m", "clean")
        try git("checkout", "-q", "-")
        let head = try git("rev-parse", "HEAD")
        try git("merge", "--squash", "clean")
        
        try checkOperationAndAbort(.squashMerge, head: head)
        XCTAssert(!FileManager.default.fileExists(atPath: "\(path!)/b.txt"), "The changes of the squash merge must be gone")
    }
    
    func testAbortOfSquashMergeFailsWithoutSquashMerge() throws {
        XCTAssertThrowsError(try repository.abortOperation(.squashMerge),
                             "A repository without a squash merge must not be reset")
    }
    
    func testAbortOfSquashMergeKeepsStagedChangesWithoutSquashMerge() throws {
        try write("b", to: "b.txt")
        try git("add", "b.txt")
        
        try? repository.abortOperation(.squashMerge)
        
        XCTAssert(try git("status", "--porcelain") == "A  b.txt", "The staged file must stay")
    }
    
    func testCherryPick() throws {
        let head = try git("rev-parse", "HEAD")
        try git("cherry-pick", "other", failing: true)
        
        try checkOperationAndAbort(.cherryPick, head: head)
    }
    
    func testSequenceOfPicksStoppedBetweenThem() throws {
        try git("checkout", "-q", "other")
        try write("b", to: "b.txt")
        try git("add", "b.txt")
        try git("commit", "-q", "-m", "other 2")
        try git("checkout", "-q", "-")
        try git("cherry-pick", "other~1", "other", failing: true)
        
        // The conflict is committed with git commit, not --continue: the pick ends, the sequence waits
        try write("resolved", to: "a.txt")
        try git("add", "a.txt")
        try git("commit", "-q", "--no-edit")
        
        // git does not take back a commit made after the sequence stopped: the abort only ends the sequence
        let head = try git("rev-parse", "HEAD")
        
        XCTAssert(!FileManager.default.fileExists(atPath: "\(path!)/.git/CHERRY_PICK_HEAD"), "The pick must be ended")
        try checkOperationAndAbort(.cherryPick, head: head)
    }
    
    func testCherryPickWithoutCommitIsNoOperation() throws {
        try git("cherry-pick", "--no-commit", "other", failing: true)
        
        XCTAssert(try git("status", "--porcelain").hasPrefix("UU"), "The pick must conflict")
        XCTAssert(try repository.operationStatus().operation == nil, "git keeps no state of a pick without a commit")
    }
    
    func testCherryPickWithReftable() throws {
        let filesPath: String = path
        path = try FileManager.createTemporaryDirectory()
        defer {
            FileManager.removeDirectory(atPath: path)
            path = filesPath
        }
        
        try git("init", "-q", "--ref-format=reftable", failing: true)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "\(path!)/.git/reftable"), "git has no reftable backend")
        
        try write("a", to: "a.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "initial")
        try git("checkout", "-q", "-b", "other")
        try write("other", to: "a.txt")
        try git("commit", "-q", "-am", "other")
        try git("checkout", "-q", "-")
        try write("main", to: "a.txt")
        try git("commit", "-q", "-am", "main")
        repository = try GitRepository(atPath: path)
        
        let head = try git("rev-parse", "HEAD")
        try git("cherry-pick", "other", failing: true)
        
        XCTAssert(!FileManager.default.fileExists(atPath: "\(path!)/.git/CHERRY_PICK_HEAD"), "reftable must keep the reference out of the files")
        try checkOperationAndAbort(.cherryPick, head: head)
    }
    
    func testRevert() throws {
        try write("main 2", to: "a.txt")
        try git("commit", "-q", "-am", "main 2")
        let head = try git("rev-parse", "HEAD")
        try git("revert", "--no-edit", "HEAD~1", failing: true)
        
        try checkOperationAndAbort(.revert, head: head)
    }
    
    func testRebase() throws {
        let head = try git("rev-parse", "HEAD")
        try git("rebase", "other", failing: true)
        
        try checkOperationAndAbort(.rebase, head: head)
    }
    
    func testRebaseIsFoundBesideWarningOfGit() throws {
        // git writes a warning about this setting before the paths it is asked for
        try git("config", "core.fsyncObjectFiles", "true")
        try git("rebase", "other", failing: true)
        
        let operation = try repository.operationStatus().operation
        
        try XCTSkipUnless(repository.lastCommand?.output.contains("warning:") == true,
                          "git writes no warning about the setting")
        XCTAssert(operation == .rebase, "The rebase must be found beside the warning")
    }
    
    func testMergeInsideRebaseIsRebase() throws {
        // A merge of two branches that add `b.txt` in two ways, rebased together with its merge commit
        let branch = try git("rev-parse", "--abbrev-ref", "HEAD")
        try git("checkout", "-q", "-b", "topic", "HEAD~1")
        try write("topic", to: "b.txt")
        try git("add", "b.txt")
        try git("commit", "-q", "-m", "topic")
        try git("checkout", "-q", "-b", "side", "HEAD~1")
        try write("side", to: "b.txt")
        try git("add", "b.txt")
        try git("commit", "-q", "-m", "side")
        try git("checkout", "-q", "topic")
        try git("merge", "side", failing: true)
        try write("both", to: "b.txt")
        try git("add", "b.txt")
        try git("commit", "-q", "--no-edit")
        let head = try git("rev-parse", "HEAD")
        try git("rebase", "--rebase-merges", branch, failing: true)
        
        XCTAssert(try !git("rev-parse", "--quiet", "--verify", "MERGE_HEAD", failing: true).isEmpty,
                  "The rebase must stop on its merge")
        try checkOperationAndAbort(.rebase, head: head)
    }
    
    func testApplyMailbox() throws {
        let patch = try git("format-patch", "-1", "--stdout", "other")
        try (patch + "\n").write(toFile: "\(path!)/.git/other.patch", atomically: true, encoding: .utf8)
        let head = try git("rev-parse", "HEAD")
        try git("am", ".git/other.patch", failing: true)
        
        try checkOperationAndAbort(.applyMailbox, head: head)
    }
}

// MARK: - Repository
private extension OperationTest {
    
    /// Checks the operation is found, and that its abort brings the repository back to the given HEAD
    func checkOperationAndAbort(_ operation: GitOperationType, head: String, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssert(try repository.operationStatus().operation == operation, "The operation must be found", file: file, line: line)
        
        try repository.abortOperation(operation)
        
        XCTAssert(try repository.operationStatus().operation == nil, "The operation must be aborted", file: file, line: line)
        XCTAssert(try git("status", "--porcelain").isEmpty, "The working copy must be clean again", file: file, line: line)
        XCTAssert(try git("rev-parse", "HEAD") == head, "HEAD must be where the operation started", file: file, line: line)
    }
    
    func write(_ text: String, to name: String) throws {
        try text.write(toFile: "\(path!)/\(name)", atomically: true, encoding: .utf8)
    }
    
    /// Runs git and returns what it wrote, trimmed; a command that may fail says so
    @discardableResult
    func git(_ arguments: String..., failing: Bool = false) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: path)
        process.environment = ProcessInfo.processInfo.environment.merging(["GIT_EDITOR": "true"]) { $1 }
        process.standardOutput = pipe
        process.standardError = Pipe()
        
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        
        XCTAssert(failing || process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
        
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
