//
//  GitVariable.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A logical variable of git, as `git var` shows it, with the type of its value.
///
/// Git works out the value itself, from the environment, the settings of the repository and of the user, and its own
/// defaults, so a variable tells what git would really use.
public struct GitVariable<Value>: Sendable {
    
    /// The name of the variable for `git var`
    let name: String
    
    /// Reads the value from what `git var` prints; nil when the output is no value of the variable
    let parse: @Sendable (String) -> Value?
}

public extension GitVariable where Value == GitIdentity {
    
    /// The person git writes as the author of a commit made now
    static var author: GitVariable<GitIdentity> {
        GitVariable(name: "GIT_AUTHOR_IDENT", parse: { GitIdentity(ident: $0) })
    }
    
    /// The person git writes as the committer of a commit made now
    static var committer: GitVariable<GitIdentity> {
        GitVariable(name: "GIT_COMMITTER_IDENT", parse: { GitIdentity(ident: $0) })
    }
}
