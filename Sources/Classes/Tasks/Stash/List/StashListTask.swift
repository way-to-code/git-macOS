//
//  ArgumentConvertible.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

class StashListTask: RepositoryTask, TaskRequirable {
    var name: String {
        return "stash"
    }
    
    private(set) var records = GitStashRecordList([])
    
    required override init(owner: GitRepository, options: ArgumentConvertible) {
        super.init(owner: owner, options: [])
        
        let writer = GitFormatEncoder()
        writer.percentEscapingStrategy = .wrapWithQuotes
        writer.hash = "%H"
        writer.shortHash = "%h"
        writer.authorName = "%an"
        writer.authorEmail = "%ae"
        writer.subject = "%s"
        writer.body = "%b"
        writer.parentHashes = "%P"
        
        // strict ISO 8601 format
        writer.commiterDate = "%cI"
        writer.refNames = "%D"
        writer.selector = "%gd"
        
        add(["list"])
        add([writer.encode()])
        add(options.toArguments())
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.stashError(message: output ?? "Unknown error")
        }
        
        let decoder = GitFormatDecoder()
        let output = standardOutput ?? ""
        
        do {
            let objects: [GitStashRecord] = try decoder.decode(output)
            let selectors: [StashSelector] = try decoder.decode(output)
            
            // The index of a stash is the one git names it by, not its place in the list
            for (stash, selector) in zip(objects, selectors) {
                guard let index = selector.index else {
                    throw GitError.stashError(message: "The index of a stash can not be read: \(selector.selector)")
                }
                
                stash.stackIndex = index
            }
            
            records = GitStashRecordList(objects)
        } catch let error as GitFormatDecoder.UnreadableRecord {
            throw GitError.stashError(message: "A record of the output of git can not be read: \(error.record)")
        }
    }
}

// MARK: - StashSelector
private struct StashSelector: Decodable {
    
    /// The name git gives a stash: `stash@{0}`
    let selector: String
    
    var index: Int? {
        let prefix = "stash@{"
        
        guard selector.hasPrefix(prefix), selector.hasSuffix("}") else {
            return nil
        }
        
        return Int(selector.dropFirst(prefix.count).dropLast())
    }
}
