//
//  GitRepository+Tree.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public extension GitRepository {
    
    /// Writes the index as a tree, as `git write-tree` does.
    ///
    /// Together with `readTree(options:)` it keeps the state of the index and brings it back. The index must have
    /// no unmerged entries.
    func writeTree() throws -> GitWriteTreeResult {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        let task = WriteTreeTask(owner: self, options: [String]())
        try task.run()
        
        return task.result
    }
    
    /// Reads a tree into the index, and into the working tree when the options say so, as `git read-tree` does.
    func readTree(options: GitReadTreeOptions) throws {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        let task = ReadTreeTask(owner: self, options: options)
        try task.run()
    }
    
    /// Makes a commit of a tree, as `git commit-tree` does.
    ///
    /// No branch, HEAD or index changes: the commit is reachable only from a reference that is pointed at it.
    func commitTree(options: GitCommitTreeOptions) throws -> GitCommitTreeResult {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        let task = CommitTreeTask(owner: self, options: options)
        try task.run()
        
        return task.result
    }
}
