//
//  GitSparseAddOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

public struct GitSparseAddOptions: ArgumentConvertible {
    /// Relative folder paths to be added to the sparse checkout.
    /// E.q. some/folder
    ///
    /// The repository keeps the mode it has. They are folders, not files, unless it is the mode of patterns
    public var filePaths: [String]
    
    public init(filePaths: [String]) {
        self.filePaths = filePaths
    }
    
    func toArguments() -> [String] {
        guard !filePaths.isEmpty else { return [] }
        
        var arguments = ["add", "--"]
        
        for path in filePaths {
            arguments.append(path)
        }
        
        return arguments
    }
}
