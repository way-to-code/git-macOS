//
//  TreeTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class TreeTest: XCTestCase {
    
    /// A repository with one commit: `a.txt` and `b.txt`
    private var path: String!
    private var repository: GitRepository!
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try write("a", to: "a.txt")
        try write("b", to: "b.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "initial")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    func testWriteTreeWritesIndex() throws {
        try write("a staged", to: "a.txt")
        try git("add", "a.txt")
        try write("a not staged", to: "a.txt")
        
        let tree = try repository.writeTree().tree
        
        XCTAssert(tree == (try git("write-tree")), "The tree must be the one git writes from the index")
        XCTAssert((try git("show", "\(tree):a.txt")) == "a staged", "The tree must have the staged content, not the one of the file")
    }
    
    func testReadTreeBringsBackIndexAndFiles() throws {
        try write("a staged", to: "a.txt")
        try git("add", "a.txt")
        let tree = try repository.writeTree().tree
        
        try write("a changed again", to: "a.txt")
        try write("c", to: "c.txt")
        try git("add", ".")
        try write("untracked", to: "u.txt")
        
        let options = GitReadTreeOptions(tree: tree)
        options.updatesWorkingTree = true
        options.discardsChanges = true
        try repository.readTree(options: options)
        
        XCTAssert(try repository.writeTree().tree == tree, "The index must be the tree again")
        XCTAssert(try read("a.txt") == "a staged", "A file must have the content of the tree")
        XCTAssert(!exists("c.txt"), "A file the tree does not have must be removed")
        XCTAssert(exists("u.txt"), "An untracked file must stay")
    }
    
    func testReadTreeDiscardsConflicts() throws {
        try makeConflict()
        
        let options = GitReadTreeOptions(tree: "HEAD")
        options.updatesWorkingTree = true
        options.discardsChanges = true
        try repository.readTree(options: options)
        
        XCTAssert(try git("status", "--porcelain").isEmpty, "The conflict must be gone")
        XCTAssert(try read("a.txt") == "a main", "The file must have the content of the tree")
    }
    
    func testReadTreeOfIndexOnly() throws {
        try write("a staged", to: "a.txt")
        try git("add", "a.txt")
        
        try repository.readTree(options: GitReadTreeOptions(tree: "HEAD"))
        
        XCTAssert(try git("diff", "--cached", "--name-only").isEmpty, "The index must be the tree")
        XCTAssert(try read("a.txt") == "a staged", "The files must not change")
    }
    
    func testReadTreeOfIndexOnlyReplacesConflicts() throws {
        try makeConflict()
        
        try repository.readTree(options: GitReadTreeOptions(tree: "HEAD"))
        
        XCTAssert(try git("ls-files", "--unmerged").isEmpty, "The index must be the tree, whatever it had")
    }
    
    func testReadTreeUpdatesFilesWithoutDiscarding() throws {
        let tree = try makeChangedTree()
        
        try repository.readTree(options: updatingOptions(tree: tree))
        
        XCTAssert(try read("a.txt") == "a of the tree", "A file without changes must have the content of the tree")
    }
    
    func testReadTreeWithoutDiscardingFailsOnChangedFile() throws {
        let tree = try makeChangedTree()
        try write("a changed", to: "a.txt")
        
        XCTAssertThrowsError(try repository.readTree(options: updatingOptions(tree: tree)),
                             "A file with changes must not be replaced")
    }
    
    func testReadTreeWithoutDiscardingKeepsChangedFile() throws {
        let tree = try makeChangedTree()
        try write("a changed", to: "a.txt")
        
        try? repository.readTree(options: updatingOptions(tree: tree))
        
        XCTAssert(try read("a.txt") == "a changed", "The changes of the file must stay")
    }
    
    func testReadTreeWithoutDiscardingFailsOnUntrackedFileOfTree() throws {
        let tree = try makeChangedTree()
        try write("c untracked", to: "c.txt")
        
        XCTAssertThrowsError(try repository.readTree(options: updatingOptions(tree: tree)),
                             "An untracked file must not be replaced")
    }
    
    func testReadTreeWithoutDiscardingKeepsUntrackedFileOfTree() throws {
        let tree = try makeChangedTree()
        try write("c untracked", to: "c.txt")
        
        try? repository.readTree(options: updatingOptions(tree: tree))
        
        XCTAssert(try read("c.txt") == "c untracked", "The untracked file must stay")
    }
    
    func testReadTreeDiscardsUntrackedFileOfTree() throws {
        let tree = try makeChangedTree()
        try write("c untracked", to: "c.txt")
        
        let options = updatingOptions(tree: tree)
        options.discardsChanges = true
        try repository.readTree(options: options)
        
        XCTAssert(try read("c.txt") == "c of the tree", "An untracked file at a path of the tree must be replaced")
    }
    
    func testCommitTreeKeepsTreeAndParents() throws {
        let head = try git("rev-parse", "HEAD")
        try write("a staged", to: "a.txt")
        try git("add", "a.txt")
        let tree = try repository.writeTree().tree
        
        let options = GitCommitTreeOptions(tree: tree, message: "commit of a tree")
        options.parents = [head]
        options.isSigned = false
        let commit = try repository.commitTree(options: options).commit
        
        XCTAssert(try git("rev-parse", "\(commit)^{tree}") == tree, "The commit must be made of the tree")
        XCTAssert(try git("rev-parse", "\(commit)^") == head, "The commit must have the parent")
        XCTAssert(try git("log", "-1", "--format=%s", commit) == "commit of a tree", "The commit must have the message")
        XCTAssert(try git("rev-parse", "HEAD") == head, "HEAD must not move")
    }
    
    func testCommitTreeWithoutParents() throws {
        let options = GitCommitTreeOptions(tree: try repository.writeTree().tree, message: "root")
        options.isSigned = false
        let commit = try repository.commitTree(options: options).commit
        
        XCTAssert(try git("rev-list", "--count", commit) == "1", "A commit without parents must be the root of its history")
    }
    
    func testCommitTreeDoesNotReadSigningSetting() throws {
        try git("config", "commit.gpgSign", "true")
        try git("config", "gpg.program", "/usr/bin/false")
        
        let options = GitCommitTreeOptions(tree: try repository.writeTree().tree, message: "not signed")
        
        XCTAssertNoThrow(try repository.commitTree(options: options), "A commit must not be signed without the option")
    }
    
    func testCommitTreeFailsWhenSigningFails() throws {
        try git("config", "gpg.program", "/usr/bin/false")
        
        let options = GitCommitTreeOptions(tree: try repository.writeTree().tree, message: "signed")
        options.isSigned = true
        
        XCTAssertThrowsError(try repository.commitTree(options: options),
                             "A commit must be signed when the options say so")
    }
    
    func testReferenceIsCreatedMovedAndDeleted() throws {
        let first = try git("rev-parse", "HEAD")
        try git("commit", "-q", "--allow-empty", "-m", "second")
        let second = try git("rev-parse", "HEAD")
        
        try repository.updateReference(options: GitUpdateReferenceOptions(name: "refs/test/reference", object: first))
        XCTAssert(try git("rev-parse", "refs/test/reference") == first, "The reference must be created")
        
        try repository.updateReference(options: GitUpdateReferenceOptions(name: "refs/test/reference", object: second))
        XCTAssert(try git("rev-parse", "refs/test/reference") == second, "The reference must be moved")
        
        try repository.deleteReference(options: GitDeleteReferenceOptions(name: "refs/test/reference"))
        XCTAssert(try git("for-each-ref", "refs/test").isEmpty, "The reference must be deleted")
    }
    
    func testReferenceToMissingObjectFails() throws {
        let options = GitUpdateReferenceOptions(name: "refs/test/reference", object: String(repeating: "0", count: 39) + "1")
        
        XCTAssertThrowsError(try repository.updateReference(options: options),
                             "A reference must not point at an object the repository does not have")
    }
    
    func testResetToCommit() throws {
        let first = try git("rev-parse", "HEAD")
        try write("a second", to: "a.txt")
        try git("commit", "-q", "-am", "second")
        try write("a changed", to: "a.txt")
        
        let options = GitResetOptions()
        options.mode = .hard
        options.commit = first
        try repository.reset(options: options)
        
        XCTAssert(try git("rev-parse", "HEAD") == first, "HEAD must be the commit")
        XCTAssert(try read("a.txt") == "a", "The files must be the ones of the commit")
    }
}

// MARK: - Repository
private extension TreeTest {
    
    /// A tree where `a.txt` is changed and `c.txt` is added; the index and the files stay the ones of the commit
    func makeChangedTree() throws -> String {
        try write("a of the tree", to: "a.txt")
        try write("c of the tree", to: "c.txt")
        try git("add", ".")
        let tree = try git("write-tree")
        try git("reset", "-q", "--hard")
        
        return tree
    }
    
    /// The options that read a tree into the index and the working tree
    func updatingOptions(tree: String) -> GitReadTreeOptions {
        let options = GitReadTreeOptions(tree: tree)
        options.updatesWorkingTree = true
        
        return options
    }
    
    /// A cherry pick without a commit that conflicts in `a.txt`
    func makeConflict() throws {
        try git("checkout", "-q", "-b", "other")
        try write("a other", to: "a.txt")
        try git("commit", "-q", "-am", "other")
        try git("checkout", "-q", "-")
        try write("a main", to: "a.txt")
        try git("commit", "-q", "-am", "main")
        try git("cherry-pick", "--no-commit", "other", failing: true)
        
        XCTAssert(try git("status", "--porcelain").hasPrefix("UU"), "The pick must conflict")
    }
    
    func write(_ text: String, to name: String) throws {
        try text.write(toFile: "\(path!)/\(name)", atomically: true, encoding: .utf8)
    }
    
    func read(_ name: String) throws -> String {
        return try String(contentsOfFile: "\(path!)/\(name)", encoding: .utf8)
    }
    
    func exists(_ name: String) -> Bool {
        return FileManager.default.fileExists(atPath: "\(path!)/\(name)")
    }
    
    /// Runs git and returns what it wrote, trimmed; a command that may fail says so
    @discardableResult
    func git(_ arguments: String..., failing: Bool = false) throws -> String {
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
        
        XCTAssert(failing || process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
        
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
