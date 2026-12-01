//
//  WriteTreeTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

class WriteTreeTask: RepositoryTask, TaskRequirable {
    
    /// The tree written from the index
    private(set) var result = GitWriteTreeResult(tree: "")
    
    // MARK: - TaskRequirable
    var name: String {
        return "write-tree"
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0, let tree = writtenObjectName() else {
            throw GitError.writeTreeError(message: output ?? "Unknown error")
        }
        
        result = GitWriteTreeResult(tree: tree)
    }
}
