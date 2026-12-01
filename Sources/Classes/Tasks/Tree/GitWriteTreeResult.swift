//
//  GitWriteTreeResult.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// The result of writing the index as a tree
public struct GitWriteTreeResult: Sendable {
    
    /// The hash of the tree
    public let tree: String
}
