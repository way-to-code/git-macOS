//
//  GitCommitTreeOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public class GitCommitTreeOptions: ArgumentConvertible {
    
    /// - Parameters:
    ///   - tree: A tree the commit is made of
    ///   - message: A message of the commit
    public init(tree: String, message: String) {
        self.tree = tree
        self.message = message
    }
    
    /// A tree the commit is made of
    public var tree: String
    
    /// A message of the commit
    public var message: String
    
    /// The parents of the commit, in their order. A commit without parents is the root of its own history
    public var parents: [String] = []
    
    /// Indicates whether the commit is signed with GPG. When nil, no option is passed and the commit is not signed:
    /// `git commit-tree` does not read the `commit.gpgSign` setting
    public var isSigned: Bool?
    
    // MARK: - ArgumentConvertible
    func toArguments() -> [String] {
        var arguments: [String] = []
        
        if let isSigned {
            arguments.append(isSigned ? "-S" : "--no-gpg-sign")
        }
        
        for parent in parents {
            arguments.append("-p")
            arguments.append(parent)
        }
        
        arguments.append("-m")
        arguments.append(message)
        arguments.append(tree)
        
        return arguments
    }
}
