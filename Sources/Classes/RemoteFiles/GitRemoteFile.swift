//
//  GitRemoteFile.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A file of a branch of a remote repository. It is on the disk once it is downloaded
public struct GitRemoteFile: Sendable {
    
    /// The path of the file, relative to the root of the repository: `config/app.plist`
    public let path: String
    
    /// Where the file is on the disk, or will be once it is downloaded
    public let url: URL
    
    /// Indicates whether the file is on the disk. Until it is, there is nothing at `url`
    public let isDownloaded: Bool
}
