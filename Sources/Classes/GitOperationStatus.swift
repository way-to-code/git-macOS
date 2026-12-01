//
//  GitOperationStatus.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// The state of a repository as to operations of git that stop in the middle
public struct GitOperationStatus: Sendable {
    
    /// The operation that stopped and waits to be continued or aborted; nil when there is none
    public let operation: GitOperationType?
}
