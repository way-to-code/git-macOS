//
//  GitSparseSetOptions.swift
//  Git-macOS
//
//  Copyright (c) Created by Max Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 
//

import Foundation

public struct GitSparseSetOptions: ArgumentConvertible {
    /// Relative folder paths to be added to the sparse checkout.
    /// E.q. some/folder
    ///
    /// They are folders, not files: git does not take a path to a file in this mode. With `noCone` they are patterns
    public var filePaths: [String]
    
    public init(filePaths: [String]) {
        self.filePaths = filePaths
    }
    
    /// When noCone is set, the input list is considered a list of patterns.
    /// This mode has a number of drawbacks, including not working with some options like --sparse-index,
    /// and git has it deprecated
    public var noCone: Bool = false
    
    func toArguments() -> [String] {
        guard !filePaths.isEmpty else { return [] }
        
        var arguments = ["set"]
        
        // The mode is passed either way: without it git keeps the mode an earlier call has set
        arguments.append(noCone ? "--no-cone" : "--cone")
        
        arguments.append("--")
        
        for path in filePaths {
            arguments.append(path)
        }
        
        return arguments
    }
}
