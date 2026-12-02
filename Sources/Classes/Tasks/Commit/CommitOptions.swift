//
//  GitCommitOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

/// A set of options used by the git clone operation
public class GitCommitOptions: ArgumentConvertible {

    public init(message: String) {
        self.message = message
    }
    
    public init(message: String, files: FileOptions) {
        self.message = message
        self.files = files
    }
    
    public enum FileOptions: ArgumentConvertible {
        
        /// Tells the command to commit only those files that were added to the index (staged for commit)
        case staged
        
        /// Tell the command to automatically stage files that have been modified and deleted, but new files you have not told Git about are not affected.
        case all
        
        func toArguments() -> [String] {
            switch self {
            case .all:
                return ["--all"]
            case .staged:
                return []
            }
        }
    }
    
    /// A person a commit is written by
    public struct Author {
        
        /// - Parameters:
        ///   - name: A name of the person
        ///   - email: An email of the person
        public init(name: String, email: String) {
            self.name = name
            self.email = email
        }
        
        /// A name of the person
        public var name: String
        
        /// An email of the person
        public var email: String
    }
    
    /// A message for commit must be provided
    public var message: String
    
    /// Options for manupilating files to commit
    public var files = FileOptions.all
    
    /// The author of the commit. When nil, git takes the author from its settings, as it does for the committer, which
    /// always comes from there
    public var author: Author?
    
    func toArguments() -> [String] {
        var arguments = [String]()
        
        // add file options
        arguments.append(contentsOf: files.toArguments())
        
        if let author = author {
            arguments.append("--author=\(author.name) <\(author.email)>")
        }
        
        // add a commit message
        arguments.append(contentsOf: ["-m", message])
        
        return arguments
    }
}
