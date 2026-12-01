//
//  StatusTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

class StatusTask: RepositoryTask, TaskRequirable {
    
    // MARK: - TaskRequirable
    var name: String {
        return "status"
    }
    
    // MARK: - Output
    private(set) var status = GitFileStatusList()
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.statusError(message: output ?? "Unknown error")
        }
        
        status = GitFileStatusList()
        
        if let output = standardOutput {
            for fileStatus in StatusTask.parse(output: output) {
                try? status.add(fileStatus)
            }
        }
    }
    
    // MARK: - Parsing
    /// Parses the output of git status in the porcelain format with entries terminated by NUL (-z).
    /// Paths are never quoted in this format, and the entry of a renamed or copied file is followed by its original path.
    static func parse(output: String) -> [GitFileStatus] {
        var statuses: [GitFileStatus] = []
        var entries = output.split(separator: "\0").makeIterator()
        
        while let entry = entries.next() {
            guard entry.count > 3 else { continue }
            
            let fileState = String(entry.prefix(2))
            let fileName = String(entry.dropFirst(3))
            var originalPath: String?
            
            if fileState.contains(GitFileStatus.ModificationState.renamed.rawValue) || fileState.contains(GitFileStatus.ModificationState.copied.rawValue) {
                originalPath = entries.next().map { String($0) }
            }
            
            statuses.append(GitFileStatus(path: fileName, state: fileState, originalPath: originalPath))
        }
        
        return statuses
    }
}
