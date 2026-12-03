//
//  VariableTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

class VariableTask<Value>: RepositoryTask, TaskRequirable {
    
    private let variable: GitVariable<Value>
    
    /// The value of the variable; nil until the task has run
    private(set) var result: Value?
    
    init(owner: GitRepository, variable: GitVariable<Value>) {
        self.variable = variable
        
        super.init(owner: owner, options: [variable.name])
    }
    
    // MARK: - TaskRequirable
    var name: String {
        return "var"
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0, let value = variable.parse(standardOutput ?? "") else {
            throw GitError.variableError(message: output ?? "Unknown error")
        }
        
        result = value
    }
}
