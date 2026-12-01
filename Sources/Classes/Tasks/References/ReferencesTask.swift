//
//  ReferencesTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

class ReferencesTask: RepositoryTask, TaskRequirable {
    
    var name: String {
        return "for-each-ref"
    }
    
    private(set) var references = [RepositoryReference]()
    
    required init(owner: GitRepository) {
        super.init(owner: owner, options: [])
        
        let writer = GitFormatEncoder()
        writer.path = "refname"
        writer.id = "objectname"
        writer.author = "authorname"
        writer.parentId = "parent"
        writer.date = "creatordate:iso8601-strict"
        writer.message = "contents"
        writer.active = "%(if)%(HEAD)%(then)true%(else)false%(end)"
        
        add([writer.encode()])
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.referencesError(message: output ?? "Unknown error")
        }
        
        // A reference to a tree or to a blob has no date and is left out
        let decoder = GitFormatDecoder()
        decoder.skipsIncompleteRecords = true
        
        do {
            let objects: [GitReference] = try decoder.decode(standardOutput ?? "")
            
            references.append(contentsOf: objects)
        } catch let error as GitFormatDecoder.UnreadableRecord {
            throw GitError.referencesError(message: "A record of the output of git can not be read: \(error.record)")
        }
    }
}
