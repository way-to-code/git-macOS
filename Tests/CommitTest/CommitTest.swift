//
//  CommitTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class CommitTest: XCTestCase {
    
    /// A repository with one commit by `Test <test@example.com>`, the person of its settings
    private var path: String!
    private var repository: GitRepository!
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try git("config", "user.name", "Test")
        try git("config", "user.email", "test@example.com")
        try write("a", to: "a.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "initial")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    func testCommitByAnotherAuthor() throws {
        try write("a changed", to: "a.txt")
        
        let options = GitCommitOptions(message: "change")
        options.author = GitCommitOptions.Author(name: "Jane Doe", email: "jane@example.com")
        try repository.commit(options: options)
        
        XCTAssert(try git("log", "-1", "--format=%an <%ae>") == "Jane Doe <jane@example.com>", "The commit must be by the given author")
        XCTAssert(try git("log", "-1", "--format=%cn <%ce>") == "Test <test@example.com>", "The committer must stay the person of the settings")
    }
    
    func testCommitByAuthorOfSettings() throws {
        try write("a changed", to: "a.txt")
        
        try repository.commit(options: GitCommitOptions(message: "change"))
        
        XCTAssert(try git("log", "-1", "--format=%an <%ae>") == "Test <test@example.com>", "The author must be the person of the settings")
    }
}

// MARK: - Repository
private extension CommitTest {
    
    func write(_ text: String, to name: String) throws {
        try text.write(toFile: "\(path!)/\(name)", atomically: true, encoding: .utf8)
    }
    
    /// Runs git and returns what it wrote, trimmed
    @discardableResult
    func git(_ arguments: String...) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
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
