//
//  SystemGit.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.
//

import Foundation
import XCTest

/// The git of the system, run in a folder to prepare and check what a test needs, apart from the library under test.
/// It commits as `Test <test@example.com>`.
struct SystemGit {
    
    /// The folder git runs in
    let folder: URL
    
    /// The variables git gets on top of the environment of the tests
    let environment: [String: String]
    
    init(folder: URL, environment: [String: String] = [:]) {
        self.folder = folder
        self.environment = environment
    }
    
    init(atPath path: String, environment: [String: String] = [:]) {
        self.init(folder: URL(fileURLWithPath: path), environment: environment)
    }
    
    /// Runs git and returns what it wrote, trimmed. A run that fails fails the test, unless it says it may fail.
    @discardableResult
    func callAsFunction(_ arguments: String..., failing: Bool = false) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = folder
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = pipe
        process.standardError = Pipe()
        
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        
        XCTAssert(failing || process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
        
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
