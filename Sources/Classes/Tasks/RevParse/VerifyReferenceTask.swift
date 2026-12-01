//
//  VerifyReferenceTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// Checks a reference exists, whatever backend keeps it: `git rev-parse --quiet --verify <reference>`
class VerifyReferenceTask: RepositoryTask, TaskRequirable {
    
    /// Whether the reference exists
    private(set) var exists = false
    
    // MARK: - TaskRequirable
    var name: String {
        return "rev-parse"
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        // git says a reference does not exist by the status 1, with no output
        guard terminationStatus == 0 || terminationStatus == 1 else {
            throw GitError.revParseError(message: output ?? "Unknown error")
        }
        
        exists = terminationStatus == 0
    }
}
