//
//  GitRemoteFileChange.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A file on the disk that is not what the branch has
public struct GitRemoteFileChange: Sendable {
    
    public enum Kind: Sendable {
        
        /// The branch has the file with another content
        case modified
        
        /// The branch does not have the file
        case added
    }
    
    /// The path of the file, relative to the root of the repository: `config/app.plist`
    public let path: String
    
    public let kind: Kind
}
