//
//  RevParseTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

class RevParseTask: RepositoryTask, TaskRequirable {
    
    /// The lines of the output: one for each requested value, and the warnings of git among them
    private(set) var lines: [String] = []
    
    // MARK: - TaskRequirable
    var name: String {
        return "rev-parse"
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.revParseError(message: output ?? "Unknown error")
        }
        
        lines = (output ?? "").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }
}
