//
//  GitCommandProgress.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// What happens while a repository works: every command of git it runs, as the command goes.
///
/// A command is reported in this order: `willRun`, then every `output` of it, then `didRun`. The password of
/// the credentials provider is masked everywhere
public enum GitCommandProgress: Sendable {
    
    /// git is started with these arguments, the command first: `["ls-tree", "-r", "-z", "HEAD"]`
    case willRun(arguments: [String])
    
    /// A part of what git writes while it works, as it is: a line, several lines or a part of one
    case output(String)
    
    /// The command has ended: its arguments, its status and everything it wrote
    case didRun(GitCommand)
}
