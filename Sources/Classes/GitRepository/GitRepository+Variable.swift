//
//  GitRepository+Variable.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public extension GitRepository {
    
    /// The value of a logical variable of git, as `git var` shows it: `value(of: .committer)` is the person git writes as
    /// the committer of a commit made now. Fails when git can not tell it, as who commits when it knows no name or email.
    func value<Value>(of variable: GitVariable<Value>) throws -> Value {
        try validateLocalPath()
        
        let task = VariableTask(owner: self, variable: variable)
        try task.run()
        
        guard let value = task.result else {
            throw GitError.variableError(message: "No value of \(variable.name)")
        }
        
        return value
    }
}
