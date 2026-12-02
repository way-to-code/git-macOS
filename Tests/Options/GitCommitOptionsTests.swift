//
//  GitCommitOptionsTests.swift
//  Git-macOS
//
//  Copyright (c) Created by Max Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 
//

import Foundation
import Git
import XCTest

final class GitCommitOptionsTests: XCTestCase {
    func test_toArguments_properlyConvertsAuthor() {
        let sut = makeSUT()
        
        sut.options.author = GitCommitOptions.Author(name: "Jane Doe", email: "jane@example.com")
        sut.assertArguments(contain: "--author=Jane Doe <jane@example.com>")
        
        sut.options.author = nil
        sut.assertArguments(doNotContain: "--author")
    }
    
    func test_toArguments_putsMessageLast() {
        let sut = makeSUT(message: "A message")
        
        sut.options.author = GitCommitOptions.Author(name: "Jane Doe", email: "jane@example.com")
        sut.assertArguments(equalTo: "--all --author=Jane Doe <jane@example.com> -m A message")
    }
}

// MARK: - SUT
fileprivate extension GitCommitOptionsTests {
    struct SUT: ArgumentConvertible {
        var options: GitCommitOptions
        
        func toArguments() -> [String] {
            options.toArguments()
        }
    }
    
    func makeSUT(message: String = "any message") -> SUT {
        return SUT(options: GitCommitOptions(message: message))
    }
}
