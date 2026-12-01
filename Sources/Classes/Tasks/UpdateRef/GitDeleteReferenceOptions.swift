//
//  GitDeleteReferenceOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public class GitDeleteReferenceOptions: ArgumentConvertible {
    
    /// - Parameter name: The full name of the reference: `refs/heads/main`, `refs/notes/review`
    public init(name: String) {
        self.name = name
    }
    
    /// The full name of the reference: `refs/heads/main`, `refs/notes/review`
    public var name: String
    
    // MARK: - ArgumentConvertible
    func toArguments() -> [String] {
        return ["-d", name]
    }
}
