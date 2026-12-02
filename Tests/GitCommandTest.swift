//
//  GitCommandTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import XCTest
import Git

class GitCommandTest: XCTestCase, RepositoryTest {
    
    var repositoryBundleName: String { "" }
    
    func testCommandLineQuotesArgumentsTheShellReads() {
        let command = GitCommand(arguments: ["commit", "-m", "Fix the badge's text", "--author=A <a@b.c>"], terminationStatus: 0, output: "")
        
        XCTAssert(command.commandLine == "git commit -m 'Fix the badge'\\''s text' '--author=A <a@b.c>'", "Arguments with spaces must be quoted")
        
        let plainCommand = GitCommand(arguments: ["fetch", "--all", "--tags", "origin/main"], terminationStatus: 0, output: "")
        
        XCTAssert(plainCommand.commandLine == "git fetch --all --tags origin/main", "Plain arguments must stay as they are")
    }
    
    func testLastCommandOfCallThatSucceeds() throws {
        let repository = try createEmptyRepositoryWithCommit()
        
        defer {
            FileManager.removeDirectory(atPath: repository.localPath!)
        }
        
        _ = try repository.listStatus()
        
        let command = try XCTUnwrap(repository.lastCommand)
        
        XCTAssert(command.arguments.first == "status", "The last command must be the status")
        XCTAssert(command.terminationStatus == 0, "The status must succeed")
    }
    
    func testProgressHandlerTellsCommandFromStartToEnd() throws {
        let repository = try createEmptyRepositoryWithCommit()
        var events: [String] = []
        
        defer {
            FileManager.removeDirectory(atPath: repository.localPath!)
        }
        
        repository.progressHandler = { progress in
            switch progress {
            case .willRun(let arguments):
                events.append("willRun \(arguments.first ?? "")")
                
            case .output:
                events.append("output")
                
            case .didRun(let command):
                events.append("didRun \(command.terminationStatus)")
            }
        }
        
        _ = try repository.listStatus()
        
        XCTAssert(events == ["willRun status", "didRun 0"], "A command must be told as started and as ended: \(events)")
    }
    
    func testLastCommandOfCallThatFails() throws {
        let repository = try createEmptyRepositoryWithCommit()
        let path = try XCTUnwrap(repository.localPath)
        
        defer {
            FileManager.removeDirectory(atPath: path)
        }
        
        _ = try repository.addRemote(name: "origin", url: URL(fileURLWithPath: "\(path)/missing"))
        
        XCTAssertThrowsError(try repository.fetchRemotes())
        
        let command = try XCTUnwrap(repository.lastCommand)
        
        XCTAssert(command.arguments.first == "fetch", "The last command must be the fetch that failed")
        XCTAssert(command.terminationStatus != 0, "The fetch must fail")
        XCTAssert(command.output.contains("missing"), "The output must say what git could not read")
    }
    
    func testPasswordIsMasked() throws {
        let path = try FileManager.createTemporaryDirectory()
        
        defer {
            FileManager.removeDirectory(atPath: path)
        }
        
        let provider = GitCredentialsProvider(username: "user", password: "secret")
        let repository = try GitRepository.create(atPath: path, options: .default, using: provider)
        
        repository.recordCommand(arguments: ["clone", "https://user:secret@example.com/repository.git"],
                                 terminationStatus: 128,
                                 output: "fatal: unable to access 'https://user:secret@example.com/repository.git/'")
        
        let command = try XCTUnwrap(repository.lastCommand)
        
        XCTAssertFalse(command.commandLine.contains("secret"), "The arguments must not show the password")
        XCTAssertFalse(command.output.contains("secret"), "The output must not show the password")
    }
}
