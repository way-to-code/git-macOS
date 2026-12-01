//
//  AbortTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// Aborts an operation that stopped in the middle: `git <command> --abort`
class AbortTask: RepositoryTask, TaskRequirable {
    
    private let command: String
    
    init(command: String, owner: GitRepository) {
        self.command = command
        
        super.init(owner: owner, options: ["--abort"])
    }
    
    // MARK: - TaskRequirable
    var name: String {
        return command
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.operationAbortError(message: output ?? "Unknown error")
        }
    }
}
