//
//  CommitTreeTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

class CommitTreeTask: RepositoryTask, TaskRequirable {
    
    /// The commit made of the tree
    private(set) var result = GitCommitTreeResult(commit: "")
    
    // MARK: - TaskRequirable
    var name: String {
        return "commit-tree"
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0, let commit = writtenObjectName() else {
            throw GitError.commitTreeError(message: output ?? "Unknown error")
        }
        
        result = GitCommitTreeResult(commit: commit)
    }
}
