//
//  GitCommitTreeResult.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// The result of making a commit of a tree
public struct GitCommitTreeResult: Sendable {
    
    /// The hash of the commit
    public let commit: String
}
