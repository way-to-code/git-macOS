//
//  GitUpdateReferenceOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public class GitUpdateReferenceOptions: ArgumentConvertible {
    
    /// - Parameters:
    ///   - name: The full name of the reference: `refs/heads/main`, `refs/notes/review`
    ///   - object: A hash or another name of the object the reference points at
    public init(name: String, object: String) {
        self.name = name
        self.object = object
    }
    
    /// The full name of the reference: `refs/heads/main`, `refs/notes/review`
    public var name: String
    
    /// A hash or another name of the object the reference points at
    public var object: String
    
    // MARK: - ArgumentConvertible
    func toArguments() -> [String] {
        return [name, object]
    }
}
