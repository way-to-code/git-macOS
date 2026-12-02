//
//  GitRemoteFilesPushOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public class GitRemoteFilesPushOptions {
    
    public init() {
    }
    
    /// Words for the hooks of the server, as `git push --push-option` passes them. The server must take them
    public var parameters: [String] = []
}
