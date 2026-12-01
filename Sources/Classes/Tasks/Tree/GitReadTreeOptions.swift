//
//  GitReadTreeOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public class GitReadTreeOptions: ArgumentConvertible {
    
    /// - Parameter tree: A tree, or a commit whose tree is read
    public init(tree: String) {
        self.tree = tree
    }
    
    /// A tree, or a commit whose tree is read
    public var tree: String
    
    /// Indicates whether the files of the working tree are updated to the tree, and the files the tree does not have
    /// removed, as `-u` does. Otherwise only the index changes, and it is replaced whatever it has
    public var updatesWorkingTree: Bool = false
    
    /// Indicates whether an update of the working tree replaces what stands in its way, as `--reset` does: unmerged
    /// entries of the index, files with changes and untracked files at the paths of the tree. Otherwise the update
    /// fails on them and changes nothing
    public var discardsChanges: Bool = false
    
    // MARK: - ArgumentConvertible
    func toArguments() -> [String] {
        var arguments: [String] = []
        
        if discardsChanges {
            arguments.append("--reset")
        } else if updatesWorkingTree {
            // git updates the working tree only as a part of a merge of the tree
            arguments.append("-m")
        }
        
        if updatesWorkingTree {
            arguments.append("-u")
        }
        
        arguments.append(tree)
        
        return arguments
    }
}
