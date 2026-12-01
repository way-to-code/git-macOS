//
//  SparseCheckoutTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class SparseCheckoutTest: XCTestCase {
    
    /// A repository with `root.txt`, `d1/x.txt` and `d2/y.txt`
    private var path: String!
    private var repository: GitRepository!
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try write("root", to: "root.txt")
        try write("x", to: "d1/x.txt")
        try write("y", to: "d2/y.txt")
        try git("add", ".")
        try git("commit", "-q", "-m", "initial")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    func testSetKeepsDirectoryAndFilesOfRoot() throws {
        try repository.sparseCheckoutSet(files: ["d1"])
        
        XCTAssert(try files() == ["d1/x.txt", "root.txt"],
                  "The cone mode must keep the directory and the files of the root")
    }
    
    func testSetWithPatternsKeepsOnlyWhatTheyMatch() throws {
        try repository.sparseCheckoutSet(options: patterns(["d2/*"]))
        
        XCTAssert(try files() == ["d2/y.txt"], "The patterns must keep only the files they match")
    }
    
    func testSetReturnsToConeModeAfterPatterns() throws {
        try repository.sparseCheckoutSet(options: patterns(["d2/*"]))
        
        try repository.sparseCheckoutSet(files: ["d1"])
        
        XCTAssert(try files() == ["d1/x.txt", "root.txt"], "The mode of an earlier call must not stay")
    }
}

// MARK: - Repository
private extension SparseCheckoutTest {
    
    /// The options of the mode that takes patterns
    func patterns(_ patterns: [String]) -> GitSparseSetOptions {
        var options = GitSparseSetOptions(filePaths: patterns)
        options.noCone = true
        
        return options
    }
    
    /// The files of the working tree, by their paths from its root
    func files() throws -> [String] {
        let root = URL(fileURLWithPath: path).resolvingSymlinksInPath().path + "/"
        let paths = try FileManager.default.subpathsOfDirectory(atPath: path).filter { !$0.hasPrefix(".git") }
        
        return paths.filter { !URL(fileURLWithPath: root + $0).hasDirectoryPath }.sorted()
    }
    
    func write(_ text: String, to name: String) throws {
        let url = URL(fileURLWithPath: "\(path!)/\(name)")
        
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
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
