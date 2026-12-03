//
//  GitIdentity.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A person as git writes them into a commit: the name and the email
public struct GitIdentity: Equatable, Sendable {
    
    /// - Parameters:
    ///   - name: A name of the person
    ///   - email: An email of the person
    public init(name: String, email: String) {
        self.name = name
        self.email = email
    }
    
    /// A name of the person
    public let name: String
    
    /// An email of the person
    public let email: String
}

extension GitIdentity {
    
    /// Reads an identity as `git var` prints it: `Name <email> 1700000000 +0400`
    init?(ident: String) {
        let line = ident.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard let open = line.range(of: " <"), let close = line.range(of: "> ", range: open.upperBound..<line.endIndex) else {
            return nil
        }
        
        self.init(name: String(line[..<open.lowerBound]), email: String(line[open.upperBound..<close.lowerBound]))
    }
}
