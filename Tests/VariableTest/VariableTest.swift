//
//  VariableTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class VariableTest: XCTestCase {
    
    /// A repository whose settings name `Jane Doe <jane@example.com>`
    private var path: String!
    private var repository: GitRepository!
    
    private var git: SystemGit {
        return SystemGit(atPath: path)
    }
    
    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()
        
        try git("init", "-q")
        try git("config", "user.name", "Jane Doe")
        try git("config", "user.email", "jane@example.com")
        
        repository = try GitRepository(atPath: path)
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }
    
    func testCommitterIsThePersonOfTheSettings() throws {
        XCTAssert(try repository.value(of: .committer) == GitIdentity(name: "Jane Doe", email: "jane@example.com"), "The committer must be the person of the settings")
    }
    
    func testAuthorIsThePersonOfTheSettings() throws {
        XCTAssert(try repository.value(of: .author) == GitIdentity(name: "Jane Doe", email: "jane@example.com"), "The author must be the person of the settings")
    }
    
    func testIdentityIsReadAsGitPrintsIt() {
        XCTAssert(GitIdentity(ident: "Jane van Doe <jane@example.com> 1700000000 +0400\n") == GitIdentity(name: "Jane van Doe", email: "jane@example.com"), "The name may have spaces")
        XCTAssert(GitIdentity(ident: "not an identity") == nil, "A line without an email is no identity")
    }
}
