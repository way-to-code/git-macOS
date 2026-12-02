//
//  RawCommandTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A task that runs the command it is given, as it is: the name of the command, its arguments and the error
/// of a failure come from the caller. The answer is the standard output, a file or the status alone
class RawCommandTask: RepositoryTask, TaskRequirable {
    
    private let command: String
    private let failure: (String) -> Error
    
    /// The statuses that are answers of the command, not failures
    var answerStatuses: Set<Int32> = [0]
    
    private(set) var terminationStatus: Int32 = 0
    
    init(command: String, owner: GitRepository, options: [String], failure: @escaping (String) -> Error) {
        self.command = command
        self.failure = failure
        
        super.init(owner: owner, options: options)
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
        self.terminationStatus = terminationStatus
        
        guard answerStatuses.contains(terminationStatus) else {
            throw failure(output ?? "Unknown error")
        }
    }
}
